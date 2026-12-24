package com.byteplus.voicechatdemo.session

import android.app.Activity
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.TextureView
import android.widget.Toast
import com.byteplus.voicechatdemo.BuildConfig
import com.byteplus.voicechatdemo.config.AppSettings
import com.ss.bytertc.engine.type.RoomState
import com.ss.bytertc.engine.type.RoomStateChangeReason
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.charset.StandardCharsets
import java.util.Locale
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/** Coordinates RTC connection, Agent lifecycle and call state. */
internal class SessionController(
    private val activity: Activity,
    private val callbacks: Callbacks,
) {
    interface Callbacks {
        val settings: AppSettings
        val isCallScreen: Boolean
        val hasVideoContainer: Boolean
        val hasSubtitleHistory: Boolean
        val hasLocalPreview: Boolean
        fun showCall(status: String?)
        fun showHome()
        fun closeCallSettings()
        fun showRemoteVideo(): TextureView
        fun showLocalPreview(): TextureView
        fun hideLocalPreview()
        fun hideDigitalHumanLoading()
        fun updateVisionControls()
        fun invalidateMediaControls()
        fun setAgentState(stage: Int)
        fun setCallStatus(value: String?)
        fun addSubtitle(item: JSONObject?)
        fun setTrialCountdown(value: String)
        fun prepareRelease()
        fun clearCallViews()
    }

    private val network: ExecutorService = Executors.newSingleThreadExecutor()
    private val agentStopNetwork: ExecutorService = Executors.newSingleThreadExecutor()
    private val trialTimer: Handler = Handler(Looper.getMainLooper())
    private val trialTick: Runnable = Runnable { updateTrialCountdown() }
    private var callDeadlineMs: Long = 0
    var callSession: JSONObject? = null
        private set
    @Volatile var calling: Boolean = false
        private set
    private var agentStartRequested: Boolean = false
    private var activeAgentRealtime: Boolean = false
    @Volatile private var agentRunning: Boolean = false
    @Volatile var agentRestartFailed: Boolean = false
        private set
    var agentJoined: Boolean = false
        private set
    var agentStartConfirmed: Boolean = false
        private set
    private var awaitingAgentLeave: Boolean = false
    var agentStage: Int = -1
        private set
    private var agentAttempt: Int = 0
    private var pendingRestartSettings: AppSettings? = null
    private var pendingRestartStreamType: Int? = null
    @Volatile var generation: Int = 0
        private set

    val muted get() = rtc.muted
    val cameraEnabled get() = rtc.cameraEnabled
    val backCamera get() = rtc.backCamera
    val screenEnabled get() = rtc.screenEnabled
    val remoteVideoUser get() = rtc.remoteVideoUser
    val visionStreamType get() = rtc.visionStreamType

    private val rtc = RtcController(activity, object : RtcController.Callbacks {
        override val settings get() = callbacks.settings
        override val calling get() = this@SessionController.calling
        override val generation get() = this@SessionController.generation
        override val visionEnabled get() = AgentController.visionEnabled(callbacks.settings)
        override val cameraAllowed get() =
            !(!callbacks.settings.realtime && callbacks.settings.character == 2 ||
                callbacks.settings.webSearch)
        override val isCallScreen get() = callbacks.isCallScreen
        override val hasVideoContainer get() = callbacks.hasVideoContainer
        override val hasLocalPreview get() = callbacks.hasLocalPreview
        override fun showRemoteVideo() = callbacks.showRemoteVideo()
        override fun showLocalPreview() = callbacks.showLocalPreview()
        override fun hideLocalPreview() = callbacks.hideLocalPreview()
        override fun invalidateMediaControls() = callbacks.invalidateMediaControls()
        override fun onRemoteVideoReady() = callbacks.hideDigitalHumanLoading()
        override fun onRoomStateChanged(state: RoomState?, reason: RoomStateChangeReason?, current: Int) =
            this@SessionController.onRoomStateChanged(state, reason, current)
        override fun onUserJoined(userId: String?, current: Int) =
            this@SessionController.onUserJoined(userId, current)
        override fun onUserLeave(userId: String?, current: Int) =
            this@SessionController.onUserLeave(userId, current)
        override fun onRoomBinaryMessageReceived(buffer: ByteBuffer?, current: Int) =
            this@SessionController.onRoomBinaryMessageReceived(buffer, current)
        override fun onFailure(current: Int, message: String?) = failCall(current, message)
    })

    fun applyNoiseReduction(enabled: Boolean) = rtc.applyNoiseReduction(enabled)
    fun toggleMicrophone() = rtc.toggleMicrophone()
    fun toggleCamera() = rtc.toggleCamera()
    fun toggleScreen() = rtc.toggleScreen()
    fun switchCamera() = rtc.switchCamera()
    fun clearRemoteVideo() = rtc.clearRemoteVideo()
    fun onCameraPermissionResult(results: IntArray) = rtc.onCameraPermissionResult(results)
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) =
        rtc.onActivityResult(requestCode, resultCode, data)

    private fun toast(message: String?) {
        Toast.makeText(activity, message, Toast.LENGTH_LONG).show()
    }

    private fun onRoomStateChanged(state: RoomState?, reason: RoomStateChangeReason?, current: Int) {
        if (state == RoomState.JOIN_SUCCESS && !agentStartRequested) {
            if (AgentController.visionEnabled(callbacks.settings) && callbacks.settings.character == 2)
                rtc.toggleScreen()
            val restartSettings = pendingRestartSettings
            val restarting = restartSettings != null
            val callSettings = restartSettings ?: callbacks.settings.copy()
            val streamType = pendingRestartStreamType ?: visionStreamType
            pendingRestartSettings = null
            pendingRestartStreamType = null
            agentStartRequested = true
            startAgent(current, callSettings, streamType, restarting)
        } else if (state == RoomState.JOIN_FAILED) {
            failCall(current, "RTC 进房失败：" + reason!!)
        }
    }

    private fun onUserJoined(userId: String?, current: Int) {
        if (!isAgentUser(userId)) return
        activity.runOnUiThread({
            if (calling && generation == current && !awaitingAgentLeave) {
                agentJoined = true
                updateAgentReadiness()
            }
        })
    }

    private fun onUserLeave(userId: String?, current: Int) {
        if (!isAgentUser(userId)) return
        activity.runOnUiThread({
            if (calling && generation == current) {
                agentJoined = false
                awaitingAgentLeave = false
                agentStage = -1
                callbacks.setAgentState(-1)
                if (agentStartConfirmed) callbacks.setCallStatus("AI preparing...")
            }
        })
    }

    private fun onRoomBinaryMessageReceived(buffer: ByteBuffer?, current: Int) {
        val stateMessage = parseBinaryMessage(buffer, 0x636F6E76)
        if (stateMessage != null) {
            if (BuildConfig.DEBUG) {
                val loggedMessage = JSONObject(stateMessage.toString())
                SessionBackend.redactSecrets(loggedMessage)
                val hasErrorInfo = (stateMessage.optJSONObject("ErrorInfo")?.length() ?: 0) > 0
                // Keep each UTF-8 log entry below Logcat's per-entry limit.
                val chunks = loggedMessage.toString().codePoints().toArray().toList()
                    .chunked(900)
                    .map { codePoints ->
                        codePoints.joinToString("") { String(Character.toChars(it)) }
                    }
                chunks.forEachIndexed { index, chunk ->
                    val message = "[VoiceChatDemo] event=conv_received generation=$current part=${index + 1}/${chunks.size} message=$chunk"
                    if (hasErrorInfo) {
                        Log.e("SessionController", message)
                    } else {
                        Log.d("SessionController", message)
                    }
                }
            }
            activity.runOnUiThread({
                if (
                    (calling &&
                        generation == current &&
                        agentJoined &&
                        !awaitingAgentLeave &&
                        callSession != null &&
                        callSession!!.optString("taskId") ==
                            stateMessage!!.optString("TaskId"))
                ) {
                    val stage = stateMessage!!.optJSONObject("Stage")
                    agentStage =
                        if (stage == null) -1 else stage!!.optInt("Code", -1)
                    if (agentStartConfirmed) callbacks.setAgentState(agentStage)
                }
            })
        }
        val subtitles = parseSubtitles(buffer)
        if (subtitles != null)
            activity.runOnUiThread({
                if (!calling || generation != current || !callbacks.hasSubtitleHistory)
                    return@runOnUiThread
                for (index in 0 until subtitles!!.length()) {
                    val item = subtitles!!.optJSONObject(index)
                    if (item != null) callbacks.addSubtitle(item)
                }
            })
    }

    fun beginCall() {
        if (!rtc.requestMicrophonePermission()) return
        calling = true
        rtc.resetForCall()
        agentStartRequested = false
        agentRestartFailed = false
        agentJoined = false
        agentStartConfirmed = false
        awaitingAgentLeave = false
        agentStage = -1
        pendingRestartSettings = null
        pendingRestartStreamType = null
        val current = ++generation
        val realtime = callbacks.settings.realtime
        callbacks.showCall("AI preparing...")
        callDeadlineMs = SystemClock.elapsedRealtime() + TRIAL_DURATION_MS
        updateTrialCountdown()
        network.execute({
            try {
                val session = rtc.createSession(realtime)
                activity.runOnUiThread({
                    if (!calling || generation != current) return@runOnUiThread
                    callSession = session
                    rtc.joinRoom(session, current, realtime)
                })
            } catch (error: Exception) {
                activity.runOnUiThread({ failCall(current, error!!.message) })
            }
        })
    }

    fun isAgentUser(userId: String?): Boolean {
        return "RobotMan_" == userId || userId != null && userId!!.startsWith("voiceChat")
    }

    private fun updateAgentReadiness() {
        if (agentStartConfirmed && agentJoined) {
            callbacks.setCallStatus(null)
            callbacks.setAgentState(agentStage)
        }
    }

    private fun stopAgentAsync(session: JSONObject?, realtime: Boolean) {
        val stop = Runnable {
            try {
                AgentController.stop(session, realtime)
            } catch (ignored: Exception) {
                /* RTC lifecycle changes must not wait for Agent cleanup. */
            }
        }
        try {
            agentStopNetwork.execute(stop)
        } catch (ignored: RejectedExecutionException) {
            stop.run()
        }
    }

    private fun startAgent(
        current: Int,
        callSettings: AppSettings = callbacks.settings.copy(),
        streamType: Int = visionStreamType,
        restarting: Boolean = false,
    ) {
        val session = callSession
        val attempt = ++agentAttempt
        network.execute({
            if (!calling || generation != current) return@execute
            try {
                AgentController.start(session, callSettings, streamType)
                if (!calling || generation != current || agentAttempt != attempt) {
                    stopAgentAsync(session, callSettings.realtime)
                    return@execute
                }
                agentRunning = true
                activeAgentRealtime = callSettings!!.realtime
                activity.runOnUiThread({
                    if (calling && generation == current && agentAttempt == attempt) {
                        agentStartConfirmed = true
                        agentRestartFailed = false
                        updateAgentReadiness()
                    }
                })
            } catch (error: Exception) {
                activity.runOnUiThread({
                    if (agentAttempt != attempt || !calling || generation != current)
                        return@runOnUiThread
                    if (restarting) {
                        agentRestartFailed = true
                        callbacks.setCallStatus("Agent 重启失败")
                        toast(if (error!!.message == null) "Agent 重启失败" else error!!.message)
                    } else {
                        failCall(current, error!!.message)
                    }
                })
            }
        })
    }

    fun restartAgent(current: Int, updatedSettings: AppSettings, streamType: Int) {
        val oldSession = callSession
        if (oldSession == null || !calling || generation != current) return
        val oldAgentRunning = agentRunning
        val oldAgentRealtime = activeAgentRealtime
        val restartGeneration = ++generation
        ++agentAttempt
        pendingRestartSettings = updatedSettings.copy()
        pendingRestartStreamType = streamType
        agentStartRequested = false
        agentRunning = false
        agentRestartFailed = false
        awaitingAgentLeave = false
        agentJoined = false
        agentStartConfirmed = false
        agentStage = -1
        callbacks.setAgentState(-1)
        callbacks.setCallStatus("AI preparing...")
        rtc.releaseRoom()
        if (oldAgentRunning) stopAgentAsync(oldSession, oldAgentRealtime)
        network.execute({
            if (!calling || generation != restartGeneration) return@execute
            try {
                val newSession = rtc.createSession(updatedSettings.realtime)
                activity.runOnUiThread({
                    if (!calling || generation != restartGeneration) return@runOnUiThread
                    callSession = newSession
                    rtc.joinRoom(newSession, restartGeneration, updatedSettings.realtime)
                })
            } catch (error: Exception) {
                activity.runOnUiThread({
                    if (calling && generation == restartGeneration) {
                        agentRestartFailed = true
                        callbacks.setCallStatus("Agent 重启失败")
                        toast(if (error!!.message == null) "Agent 重启失败" else error!!.message)
                    }
                })
            }
        })
    }

    private fun parseBinaryMessage(input: ByteBuffer?, magic: Int): JSONObject? {
        if (input == null) return null
        try {
            val data = input!!.duplicate()!!.order(ByteOrder.BIG_ENDIAN)
            if (data!!.remaining() < 8 || data!!.getInt() != magic) return null
            val length = data!!.getInt()
            if (length <= 0 || length > 16384 || length != data!!.remaining()) return null
            val bytes = ByteArray(length)
            data!!.get(bytes)
            return JSONObject(String(bytes, StandardCharsets.UTF_8))
        } catch (ignored: Exception) {
            return null
        }
    }

    private fun parseSubtitles(input: ByteBuffer?): JSONArray? {
        val message = parseBinaryMessage(input, 0x73756276)
        return if (message == null) null else message!!.optJSONArray("data")
    }

    fun updateTrialCountdown() {
        trialTimer.removeCallbacks(trialTick)
        if (!calling || callDeadlineMs == 0L) return
        val remaining = Math.max(0, callDeadlineMs - SystemClock.elapsedRealtime())
        if (remaining == 0L) {
            endCall()
            return
        }
        val seconds = (remaining + 999) / 1000
        callbacks.setTrialCountdown(
                String.format(
                    Locale.US,
                    "Free trial duration: %02d:%02d",
                    seconds / 60,
                    seconds % 60,
                )
            )
        trialTimer.postDelayed(trialTick, Math.min(1000, remaining))
    }

    private fun failCall(current: Int, message: String?) {
        if (generation != current) return
        endCall()
        toast(if (message == null) "连接失败，请检查服务端配置" else message)
    }

    fun endCall() {
        calling = false
        ++generation
        pendingRestartSettings = null
        pendingRestartStreamType = null
        callbacks.closeCallSettings()
        val endingSession = callSession
        callSession = null
        val shouldStop = agentStartRequested
        if (endingSession != null && shouldStop) {
            network.execute({
                try {
                    if (agentRunning) AgentController.stop(endingSession, activeAgentRealtime)
                } catch (ignored: Exception) {
                    /* RTC cleanup must still complete. */
                } finally {
                    agentRunning = false
                }
            })
        }
        releaseRoom()
        callbacks.showHome()
    }

    fun destroy() {
        ++generation
        calling = false
        pendingRestartSettings = null
        pendingRestartStreamType = null
        if (callSession != null && agentStartRequested) {
            val endingSession = callSession
            network.execute({
                try {
                    if (agentRunning) AgentController.stop(endingSession, activeAgentRealtime)
                } catch (ignored: Exception) {} finally {
                    agentRunning = false
                }
            })
        }
        callbacks.closeCallSettings()
        releaseRoom()
        network.shutdown()
        agentStopNetwork.shutdown()
    }

    fun refreshCallSettings() {
        rtc.cancelScreenRequest()
        val vision = AgentController.visionEnabled(callbacks.settings)
        if (!vision || callbacks.settings.character == 2 && !callbacks.settings.realtime) {
            if (cameraEnabled) rtc.stopCameraCapture()
        }
        if (!vision || callbacks.settings.character != 2) {
            if (screenEnabled) rtc.stopScreenCapture()
        }
        rtc.resetVisionStreamType()
        if (vision && callbacks.settings.character == 2 && !screenEnabled) rtc.toggleScreen()
        callbacks.updateVisionControls()
    }

    private fun releaseRoom() {
        trialTimer.removeCallbacks(trialTick)
        callDeadlineMs = 0
        callbacks.prepareRelease()
        rtc.releaseRoom()
        callbacks.clearCallViews()
    }

    companion object {
        private val TRIAL_DURATION_MS: Long = 30 * 60 * 1000L
    }
}

// Both RTC credentials and Agent requests use the same proxy transport.
internal object SessionBackend {
    val TAG: String = "VoiceChatDemoApi"
    private val PROXY: String = "https://demo.volcvideo.com/proxy/demo/aigc/"

    @Throws(Exception::class)
    fun redactSecrets(value: Any?) {
        if (value is JSONObject) {
            val `object` = value as JSONObject?
            val keys = `object`!!.keys()
            while (keys!!.hasNext()) {
                val key = keys!!.next()
                val lower = key!!.lowercase(Locale.ROOT)
                if (
                    (lower!!.contains("token") ||
                        lower!!.contains("key") ||
                        lower!!.contains("secret") ||
                        lower!!.contains("password") ||
                        lower!!.contains("authorization") ||
                        lower!!.contains("cookie") ||
                        "voice" == lower ||
                        "systemmessages" == lower ||
                        "usermessages" == lower ||
                        "instructions" == lower ||
                        "welcomemessage" == lower ||
                        "paramsstring" == lower ||
                        "extradata" == lower ||
                        "extraheader" == lower ||
                        "url" == lower)
                ) {
                    `object`!!.put(key, "[REDACTED]")
                } else {
                    redactSecrets(`object`!!.get(key))
                }
            }
        } else if (value is JSONArray) {
            val array = value as JSONArray?
            for (i in 0 until array!!.length()) redactSecrets(array!!.get(i))
        }
    }

    @Throws(Exception::class)
    fun request(
        method: String?,
        path: String?,
        body: JSONObject?,
        realtime: Boolean,
    ): JSONObject? {
        val connection = URL(PROXY + path!!).openConnection() as HttpURLConnection?
        connection!!.setRequestMethod(method)
        connection!!.setConnectTimeout(8000)
        connection!!.setReadTimeout(20000)
        if (realtime) {
            connection!!.setRequestProperty("x-tt-env", "ppe_test_bp_voicechat")
            connection!!.setRequestProperty("x-use-ppe", "1")
        }
        if (body != null) {
            connection!!.setRequestProperty("Content-Type", "application/json")
            connection!!.setDoOutput(true)
        }
        var status = -1
        var errorCode: String? = ""
        try {
            if (BuildConfig.DEBUG) {
                try {
                    val requestLog =
                        JSONObject()
                            .put("method", method)
                            .put("path", path)
                            .put("headers", JSONObject(connection!!.getRequestProperties()))
                            .put(
                                "body",
                                if (body == null) JSONObject.NULL else JSONObject(body!!.toString()),
                            )
                    redactSecrets(requestLog)
                    val text = requestLog!!.toString()
                    var start = 0
                    var part = 1
                    while (start < text!!.length) {
                        var end = Math.min(start + 900, text!!.length)
                        if (end < text!!.length && Character.isHighSurrogate(text!![end - 1])) end--
                        Log.d(
                            TAG,
                            "[VoiceChatDemo] proxy request (part " + part + "): " + text!!.substring(start, end),
                        )
                        start = end
                        part++
                    }
                } catch (ignored: Exception) {
                    Log.w(TAG, "[VoiceChatDemo] proxy request logging skipped")
                }
            }
            if (body != null) {
                connection!!
                    .getOutputStream()!!
                    .use({ output ->
                        output!!.write(body!!.toString().toByteArray(StandardCharsets.UTF_8))
                    })
            }
            status = connection!!.getResponseCode()
            val stream =
                if (status >= 400) connection!!.getErrorStream() else connection!!.getInputStream()
            if (stream == null) {
                Log.e(TAG, "[VoiceChatDemo] The proxy returned no response. status=$status")
                throw IllegalStateException("proxy 无响应 (" + status + ")")
            }
            val output = ByteArrayOutputStream()
            stream!!.use({ input ->
                val chunk = ByteArray(4096)
                while (true) {
                    val count = input!!.read(chunk)
                    if (count == -1) break
                    if (output.size() + count > 65536) {
                        Log.e(TAG, "[VoiceChatDemo] The proxy response exceeds 64 KiB.")
                        throw IllegalStateException("proxy 响应过大")
                    }
                    output.write(chunk, 0, count)
                }
            })
            val response: JSONObject?
            try {
                response = JSONObject(output.toString(StandardCharsets.UTF_8!!.name()))
            } catch (error: JSONException) {
                if (status >= 400) {
                    Log.e(TAG, "[VoiceChatDemo] Proxy HTTP error response is not valid JSON. status=$status")
                    throw IllegalStateException("proxy 请求失败：HTTP " + status, error)
                }
                Log.e(TAG, "[VoiceChatDemo] Proxy response is not valid JSON.")
                throw error
            }

            val metadata = response!!.optJSONObject("ResponseMetadata")
            val error = if (metadata == null) null else metadata!!.optJSONObject("Error")
            if (error != null) {
                val code = error!!.optString("Code", "")
                errorCode =
                    if (code!!.matches(("[A-Za-z0-9_.-]{1,100}").toRegex())) code else "[REDACTED]"
            }
            if (status >= 400 || error != null) {
                Log.e(TAG, "[VoiceChatDemo] Proxy request failed. status=$status code=$errorCode")
                throw IllegalStateException(
                    ("proxy 请求失败：" +
                        (if (error == null) "HTTP " + status
                        else error!!.optString("Code", "未知错误")))
                )
            }
            return response
        } catch (failure: Exception) {
            Log.e(
                TAG,
                "[VoiceChatDemo] event=request_failed method=$method route=$path status=$status code=$errorCode type=${failure.javaClass.simpleName}",
            )
            throw failure
        } finally {
            connection!!.disconnect()
        }
    }
}
