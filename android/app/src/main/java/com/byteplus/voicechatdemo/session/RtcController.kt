package com.byteplus.voicechatdemo.session

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.util.Log
import android.view.TextureView
import android.widget.Toast
import com.byteplus.voicechatdemo.BuildConfig
import com.byteplus.voicechatdemo.config.AppSettings
import com.ss.bytertc.base.media.screen.RXScreenCaptureService
import com.ss.bytertc.engine.RTCEngine
import com.ss.bytertc.engine.RTCRoom
import com.ss.bytertc.engine.RTCRoomConfig
import com.ss.bytertc.engine.UserInfo
import com.ss.bytertc.engine.VideoCanvas
import com.ss.bytertc.engine.VideoEncoderConfig
import com.ss.bytertc.engine.data.CameraId
import com.ss.bytertc.engine.data.EngineConfig
import com.ss.bytertc.engine.data.ScreenMediaType
import com.ss.bytertc.engine.data.StreamInfo
import com.ss.bytertc.engine.data.VideoFrameInfo
import com.ss.bytertc.engine.handler.IRTCEngineEventHandler
import com.ss.bytertc.engine.handler.IRTCRoomEventHandler
import com.ss.bytertc.engine.type.AnsMode
import com.ss.bytertc.engine.type.AudioScenarioType
import com.ss.bytertc.engine.type.ChannelProfile
import com.ss.bytertc.engine.type.RoomState
import com.ss.bytertc.engine.type.RoomStateChangeReason
import java.nio.ByteBuffer
import java.security.SecureRandom
import java.util.Locale
import java.util.UUID
import org.json.JSONArray
import org.json.JSONObject

/** Manages RTC credentials, room connections and local media capture. */
internal class RtcController(
    private val activity: Activity,
    private val callbacks: Callbacks,
) {
    interface Callbacks {
        val settings: AppSettings
        val calling: Boolean
        val generation: Int
        val visionEnabled: Boolean
        val cameraAllowed: Boolean
        val isCallScreen: Boolean
        val hasVideoContainer: Boolean
        val hasLocalPreview: Boolean
        fun showRemoteVideo(): TextureView
        fun showLocalPreview(): TextureView
        fun hideLocalPreview()
        fun invalidateMediaControls()
        fun onRemoteVideoReady()
        fun onRoomStateChanged(state: RoomState?, reason: RoomStateChangeReason?, current: Int)
        fun onUserJoined(userId: String?, current: Int)
        fun onUserLeave(userId: String?, current: Int)
        fun onRoomBinaryMessageReceived(buffer: ByteBuffer?, current: Int)
        fun onFailure(current: Int, message: String?)
    }

    private val TAG get() = SessionBackend.TAG
    private val calling get() = callbacks.calling
    private val generation get() = callbacks.generation
    private var engine: RTCEngine? = null
    private var room: RTCRoom? = null
    var remoteVideoUser: String? = null
        private set
    var muted: Boolean = false
        private set
    var cameraEnabled: Boolean = false
        private set
    var backCamera: Boolean = false
        private set
    var screenEnabled: Boolean = false
        private set
    private var screenRequestPending: Boolean = false
    var visionStreamType: Int = 0
        private set
    private var screenRequestGeneration: Int = 0
    private var cameraRequestGeneration: Int = 0

    @Throws(Exception::class)
    fun createSession(realtime: Boolean): JSONObject? {
        val app = SessionBackend.request("GET", "getAIGCConfig?Env=online&Area=oversea", null, realtime)
        if (BuildConfig.DEBUG) {
            val safeApp = JSONObject(app!!.toString())
            SessionBackend.redactSecrets(safeApp)
            Log.d(TAG, "[VoiceChatDemo] getAIGCConfig response: " + safeApp)
        }
        val appId = app!!.getJSONObject("Result").getString("AppId")
        if (appId!!.isEmpty()) {
            Log.e(TAG, "[VoiceChatDemo] The proxy did not return an AppId.")
            throw IllegalStateException("proxy 未返回 AppId")
        }
        val userId = UUID.randomUUID()!!.toString()
        val roomId =
            (if (realtime) "videoone-voicechat-android-demo-realtime-"
            else "videoone-voicechat-android-demo-non-realtime-") +
                String.format(Locale.ROOT, "%09d", SecureRandom().nextInt(1000000000))
        val token =
            SessionBackend.request(
                "POST",
                "proxyRTCToken",
                JSONObject().put("room_id", roomId).put("user_id", userId).put("Area", "oversea"),
                realtime,
            )
        if (BuildConfig.DEBUG) {
            val safeToken = JSONObject(token!!.toString())
            SessionBackend.redactSecrets(safeToken)
            Log.d(TAG, "[VoiceChatDemo] proxyRTCToken response: " + safeToken)
        }
        val rtcToken = token!!.getJSONObject("Result").getString("Token")
        if (rtcToken!!.isEmpty()) {
            Log.e(TAG, "[VoiceChatDemo] The proxy did not return an RTC token.")
            throw IllegalStateException("proxy 未返回 RTC Token")
        }
        if (BuildConfig.DEBUG) {
            Log.d(
                TAG,
                ("[VoiceChatDemo] RTC session: " +
                    JSONObject()
                        .put("AppId", appId)
                        .put("RoomId", roomId)
                        .put("UserId", userId)
                        .put("TaskId", userId)
                        .put("Token", "[REDACTED]")
                        .toString()),
            )
        }
        return JSONObject()
            .put("appId", appId)
            .put("roomId", roomId)
            .put("userId", userId)
            .put("token", rtcToken)
            .put("taskId", userId)
    }

    fun requestMicrophonePermission(): Boolean {
        if (
            (Build.VERSION.SDK_INT >= 23 &&
                (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) !=
                    PackageManager.PERMISSION_GRANTED))
        ) {
            activity.requestPermissions(
                arrayOf<String>(Manifest.permission.RECORD_AUDIO),
                MICROPHONE_PERMISSION,
            )
            return false
        }
        return true
    }

    fun resetForCall() {
        muted = false
        cameraEnabled = false
        backCamera = false
        screenEnabled = false
        screenRequestPending = false
        visionStreamType = 0
    }

    fun cancelScreenRequest() { screenRequestPending = false }

    fun resetVisionStreamType() { visionStreamType = 0 }

    fun clearRemoteVideo() {
        if (engine != null && remoteVideoUser != null) {
            engine!!.setRemoteVideoCanvas(remoteVideoUser, null)
        }
        remoteVideoUser = null
    }

    fun onCameraPermissionResult(results: IntArray) {
        if (calling && cameraRequestGeneration == generation && callbacks.isCallScreen) {
            if (results.isNotEmpty() && results[0] == PackageManager.PERMISSION_GRANTED)
                toggleCamera()
            else toast("开启摄像头需要摄像头权限")
        }
    }

    private fun toast(message: String?) {
        Toast.makeText(activity, message, Toast.LENGTH_LONG).show()
    }

    private fun showLocalPreview(): Int {
        val surface = callbacks.showLocalPreview()
        val canvas = VideoCanvas()
        canvas.renderView = surface
        canvas.renderMode = VideoCanvas.RENDER_MODE_HIDDEN
        val result = engine!!.setLocalVideoCanvas(canvas)
        if (result < 0) hideLocalPreview()
        return result
    }

    private fun hideLocalPreview() {
        if (engine != null) engine!!.setLocalVideoCanvas(null)
        callbacks.hideLocalPreview()
    }

    fun switchCamera(): Boolean {
        if (!cameraEnabled || engine == null) return false
        val result = engine!!.switchCamera(
            if (backCamera) CameraId.CAMERA_ID_FRONT else CameraId.CAMERA_ID_BACK
        )
        if (result < 0) {
            toast("摄像头翻转失败：" + result)
            return false
        }
        backCamera = !backCamera
        return true
    }

    fun applyNoiseReduction(enabled: Boolean): Boolean {
        if (engine == null) return true
        val result =
            engine!!.setAnsMode(if (enabled) AnsMode.ANS_MODE_HIGH else AnsMode.ANS_MODE_DISABLE)
        if (result < 0) toast("RTC 降噪设置失败：" + result)
        return result >= 0
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (
            (requestCode != SCREEN_PERMISSION ||
                !calling ||
                screenRequestGeneration != generation ||
                !callbacks.isCallScreen ||
                engine == null ||
                room == null)
        )
            return
        if (!screenRequestPending) return
        screenRequestPending = false
        if (resultCode != Activity.RESULT_OK || data == null) return
        if (!callbacks.visionEnabled) return
        try {
            val encoderConfig = VideoEncoderConfig()
            encoderConfig.width = 720
            encoderConfig.height = 1280
            encoderConfig.frameRate = 15
            encoderConfig.maxBitrate = 1600
            var result = engine!!.setVideoEncoderConfig(encoderConfig)
            if (result < 0) {
                Log.e(TAG, "[VoiceChatDemo] Failed to configure screen encoding: $result")
                throw IllegalStateException("屏幕编码配置失败：" + result)
            }
            if (Build.VERSION.SDK_INT >= 29) {
                val options = Intent()
                options.putExtra(
                    RXScreenCaptureService.KEY_SMALL_ICON,
                    android.R.drawable.ic_menu_share,
                )
                options.putExtra(
                    RXScreenCaptureService.KEY_LARGE_ICON,
                    android.R.drawable.ic_menu_share,
                )
                options.putExtra(
                    RXScreenCaptureService.KEY_LAUNCH_ACTIVITY,
                    activity.javaClass.getCanonicalName(),
                )
                options.putExtra(RXScreenCaptureService.KEY_CONTENT_TEXT, "Sharing your screen")
                options.putExtra(RXScreenCaptureService.KEY_RESULT_DATA, data)
                activity.startForegroundService(
                    RXScreenCaptureService.getServiceIntent(
                        activity,
                        RXScreenCaptureService.COMMAND_LAUNCH,
                        options,
                    )
                )
            }
            result = engine!!.startScreenCapture(ScreenMediaType.SCREEN_MEDIA_TYPE_VIDEO_ONLY, data)
            if (result < 0) {
                Log.e(TAG, "[VoiceChatDemo] Failed to start screen capture: $result")
                throw IllegalStateException("屏幕采集启动失败：" + result)
            }
            result = room!!.publishStreamVideo(true)
            if (result < 0) {
                engine!!.stopScreenCapture()
                Log.e(TAG, "[VoiceChatDemo] Failed to publish screen sharing: $result")
                throw IllegalStateException("屏幕共享发布失败：" + result)
            }
            screenEnabled = true
            callbacks.invalidateMediaControls()
            if (cameraEnabled && !stopCameraCapture()) {
                stopScreenCapture()
                return
            }
            visionStreamType = 0
        } catch (error: Exception) {
            stopScreenService()
            toast(if (error!!.message == null) "无法启动屏幕共享" else error!!.message)
        }
    }

    fun joinRoom(session: JSONObject?, current: Int, realtime: Boolean) {
        try {
            val config = EngineConfig()
            config.context = activity.getApplicationContext()
            config.appID = session!!.getString("appId")
            config.parameters = JSONObject().put("rtc.fg_config", "aigc_media_360=true")
            if (realtime) {
                config.parameters!!.put("rtc.env", 2)
                config.parameters!!.put("config_hosts", "rtc-test.bytedance.com")
                config.parameters!!.put(
                    "access_hosts",
                    JSONArray()
                        .put("rtc-access-test.bytedance.com")
                        .put("rtc-access-va-test.bytedance.com"),
                )
            }
            engine =
                RTCEngine.createRTCEngine(
                    config,
                    object : IRTCEngineEventHandler() {
                        public override fun onFirstRemoteVideoFrameDecoded(
                            userId: String?,
                            stream: StreamInfo?,
                            frame: VideoFrameInfo?,
                        ) {
                            activity.runOnUiThread({
                                if (
                                    !calling ||
                                        generation != current ||
                                        engine == null ||
                                        !callbacks.hasVideoContainer
                                )
                                    return@runOnUiThread
                                remoteVideoUser = userId
                                val surface = callbacks.showRemoteVideo()
                                val canvas = VideoCanvas()
                                canvas.renderView = surface
                                canvas.renderMode = VideoCanvas.RENDER_MODE_HIDDEN
                                engine!!.setRemoteVideoCanvas(remoteVideoUser, canvas)
                                callbacks.onRemoteVideoReady()
                            })
                        }

                    },
                )
            if (engine == null) {
                Log.e(TAG, "[VoiceChatDemo] Failed to create the RTC engine.")
                throw IllegalStateException("RTC 引擎创建失败")
            }
//            val aecResult =
//                engine!!.setRuntimeParameters(JSONObject().put("rtc.aec_option", 1))
//            if (aecResult < 0) {
//                Log.e(TAG, "[VoiceChatDemo] Failed to enable AEC: $aecResult")
//            } else {
//                Log.e(TAG, "[VoiceChatDemo] Succeeded to enable AEC: $aecResult")
//            }
            engine!!.setAudioScenario(AudioScenarioType.AICLIENT)
            room = engine!!.createRTCRoom(session!!.getString("roomId"))
            if (room == null) {
                Log.e(TAG, "[VoiceChatDemo] Failed to create the RTC room.")
                throw IllegalStateException("RTC 房间创建失败")
            }
            room!!.setRTCRoomEventHandler(
                object : IRTCRoomEventHandler() {
                    public override fun onRoomStateChangedWithReason(
                        roomId: String?,
                        userId: String?,
                        state: RoomState?,
                        reason: RoomStateChangeReason?,
                    ) {
                        activity.runOnUiThread({
                            if (!calling || generation != current) return@runOnUiThread
                            callbacks.onRoomStateChanged(state, reason, current)
                        })
                    }

                    public override fun onUserJoined(user: UserInfo?) {
                        callbacks.onUserJoined(user!!.getUid(), current)
                    }

                    public override fun onUserLeave(userId: String?, reason: Int) {
                        callbacks.onUserLeave(userId, current)
                    }

                    public override fun onRoomBinaryMessageReceived(
                        userId: String?,
                        buffer: ByteBuffer?,
                    ) {
                        callbacks.onRoomBinaryMessageReceived(buffer, current)
                    }
                }
            )
            if (!muted) {
                val capture = engine!!.startAudioCapture()
                if (capture < 0) {
                    Log.e(TAG, "[VoiceChatDemo] Failed to start microphone capture: $capture")
                    throw IllegalStateException("麦克风采集启动失败：" + capture)
                }
            }
            applyNoiseReduction(callbacks.settings.aiNoise)
            val roomConfig =
                RTCRoomConfig(
                    ChannelProfile.CHANNEL_PROFILE_LIVE,
                    null,
                    true,
                    true,
                    true,
                    true,
                )
            val result =
                room!!.joinRoom(
                    session!!.getString("token"),
                    UserInfo(session!!.getString("userId"), ""),
                    true,
                    roomConfig,
                )
            if (result < 0) {
                Log.e(TAG, "[VoiceChatDemo] RTC room join request failed: $result")
                throw IllegalStateException("RTC 进房请求失败：" + result)
            }
        } catch (error: Exception) {
            callbacks.onFailure(current, error!!.message)
        }
    }

    fun toggleMicrophone() {
        if (engine == null) {
            toast("RTC 连接中，请稍候")
            return
        }
        val result = if (muted) engine!!.startAudioCapture() else engine!!.stopAudioCapture()
        if (result < 0) {
            toast("麦克风切换失败：" + result)
            return
        }
        muted = !muted
        callbacks.invalidateMediaControls()
    }

    fun toggleCamera() {
        if (!callbacks.cameraAllowed) return
        if (engine == null) {
            toast("RTC 连接中，请稍候")
            return
        }
        if (
            (!cameraEnabled &&
                Build.VERSION.SDK_INT >= 23 &&
                activity.checkSelfPermission(Manifest.permission.CAMERA) !=
                    PackageManager.PERMISSION_GRANTED)
        ) {
            cameraRequestGeneration = generation
            activity.requestPermissions(arrayOf<String>(Manifest.permission.CAMERA), CAMERA_PERMISSION)
            return
        }
        if (cameraEnabled) {
            if (!stopCameraCapture()) return
        } else {
            var result = showLocalPreview()
            if (result >= 0) result = engine!!.startVideoCapture()
            if (result < 0) {
                hideLocalPreview()
                toast("摄像头切换失败：" + result)
                return
            }
            cameraEnabled = true
            callbacks.invalidateMediaControls()
            if (screenEnabled && !stopScreenCapture()) {
                stopCameraCapture()
                return
            }
        }
        if (callbacks.visionEnabled) {
            visionStreamType = 0
        }
    }

    fun stopCameraCapture(): Boolean {
        val result = engine!!.stopVideoCapture()
        if (result < 0) {
            toast("摄像头关闭失败：" + result)
            return false
        }
        hideLocalPreview()
        cameraEnabled = false
        callbacks.invalidateMediaControls()
        return true
    }

    fun toggleScreen() {
        if (!callbacks.visionEnabled) return
        if (engine == null || room == null) {
            toast("RTC 连接中，请稍候")
            return
        }
        if (screenEnabled) {
            if (!stopScreenCapture()) return
            visionStreamType = 0
        } else {
            if (screenRequestPending) return
            val manager =
                activity.getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager?
            if (manager == null) {
                toast("当前设备不支持屏幕共享")
                return
            }
            screenRequestGeneration = generation
            screenRequestPending = true
            activity.startActivityForResult(manager!!.createScreenCaptureIntent(), SCREEN_PERMISSION)
        }
    }

    fun stopScreenCapture(): Boolean {
        val result = engine!!.stopScreenCapture()
        if (result < 0) {
            toast("屏幕共享关闭失败：" + result)
            return false
        }
        room!!.publishStreamVideo(false)
        stopScreenService()
        screenEnabled = false
        callbacks.invalidateMediaControls()
        return true
    }

    private fun stopScreenService() {
        if (Build.VERSION.SDK_INT >= 29 && RXScreenCaptureService.serviceStarted!!.get()) {
            activity.startForegroundService(
                RXScreenCaptureService.getServiceIntent(
                    activity,
                    RXScreenCaptureService.COMMAND_STOP_SERVICE,
                    null,
                )
            )
        }
    }

    fun releaseRoom() {
        if (engine != null) {
            if (screenEnabled) {
                engine!!.stopScreenCapture()
                if (room != null) room!!.publishStreamVideo(false)
                stopScreenService()
                screenEnabled = false
            }
            if (cameraEnabled) {
                engine!!.stopVideoCapture()
                cameraEnabled = false
            }
            if (callbacks.hasLocalPreview) hideLocalPreview()
            if (!muted) engine!!.stopAudioCapture()
        }
        if (room != null) {
            room!!.leaveRoom()
            room!!.destroy()
            room = null
        }
        if (engine != null) {
            if (remoteVideoUser != null) engine!!.setRemoteVideoCanvas(remoteVideoUser, null)
            remoteVideoUser = null
            RTCEngine.destroyRTCEngine()
            engine = null
        }
    }

    companion object {
        private val MICROPHONE_PERMISSION: Int = 40
        private val CAMERA_PERMISSION: Int = 41
        private val SCREEN_PERMISSION: Int = 42
    }
}
