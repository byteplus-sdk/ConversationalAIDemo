package com.byteplus.voicechatdemo

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.os.Bundle
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.Toast
import com.byteplus.voicechatdemo.config.AppSettings
import com.byteplus.voicechatdemo.session.SessionController
import com.byteplus.voicechatdemo.ui.CallScreen
import com.byteplus.voicechatdemo.ui.HomeScreen
import com.byteplus.voicechatdemo.ui.ModelSettingsScreen
import com.byteplus.voicechatdemo.ui.SettingsScreen
import org.json.JSONObject

// Navigation and settings are shared by screens; call state stays in its controller.
internal class UiState(@Volatile var settings: AppSettings) {
    lateinit var draft: AppSettings
    var root: FrameLayout? = null
    var callRoot: FrameLayout? = null
    var screen = "home"
    val configurationPages = mutableMapOf<String, LinearLayout>()
    val configurationBindings = mutableMapOf<String, MutableList<() -> Unit>>()
}

internal interface Navigation {
    fun showHome()
    fun showSettings()
    fun showCallSettings()
    fun closeCallSettings()
    fun showCharacterConfig()
    fun showCharacterSheet(fromSettings: Boolean)
    fun beginCall()
    fun confirmSettings()
}

class MainActivity : Activity() {
    private lateinit var state: UiState
    private lateinit var homeScreen: HomeScreen
    private lateinit var settingsScreen: SettingsScreen
    private lateinit var modelSettingsScreen: ModelSettingsScreen
    private lateinit var callScreen: CallScreen
    private lateinit var session: SessionController

    private val navigation = object : Navigation {
        override fun showHome() = homeScreen.showHome()
        override fun showSettings() = settingsScreen.showSettings()
        override fun showCallSettings() = this@MainActivity.showCallSettings()
        override fun closeCallSettings() = this@MainActivity.closeCallSettings()
        override fun showCharacterConfig() = settingsScreen.showCharacterConfig()
        override fun showCharacterSheet(fromSettings: Boolean) =
            settingsScreen.showCharacterSheet(fromSettings)
        override fun beginCall() = session.beginCall()
        override fun confirmSettings() = this@MainActivity.confirmSettings()
    }

    private val callControls = object : CallScreen.Controls {
        override val calling get() = session.calling
        override val muted get() = session.muted
        override val cameraEnabled get() = session.cameraEnabled
        override val backCamera get() = session.backCamera
        override val screenEnabled get() = session.screenEnabled
        override val remoteVideoUser get() = session.remoteVideoUser
        override val callSession get() = session.callSession
        override val agentStartConfirmed get() = session.agentStartConfirmed
        override val agentJoined get() = session.agentJoined
        override val agentStage get() = session.agentStage
        override fun toggleMicrophone() = session.toggleMicrophone()
        override fun toggleCamera() = session.toggleCamera()
        override fun toggleScreen() = session.toggleScreen()
        override fun endCall() = session.endCall()
        override fun switchCamera() = session.switchCamera()
        override fun clearRemoteVideo() = session.clearRemoteVideo()
        override fun isAgentUser(userId: String?) = session.isAgentUser(userId)
    }

    private val sessionCallbacks = object : SessionController.Callbacks {
        override val settings get() = state.settings
        override val isCallScreen get() = state.screen == "call"
        override val hasVideoContainer get() = callScreen.hasVideoContainer
        override val hasSubtitleHistory get() = callScreen.hasSubtitleHistory
        override val hasLocalPreview get() = callScreen.hasLocalPreview
        override fun showCall(status: String?) = callScreen.showCall(status)
        override fun showHome() = homeScreen.showHome()
        override fun closeCallSettings() = this@MainActivity.closeCallSettings()
        override fun showRemoteVideo() = callScreen.showRemoteVideo()
        override fun showLocalPreview() = callScreen.showLocalPreview()
        override fun hideLocalPreview() = callScreen.hideLocalPreview()
        override fun hideDigitalHumanLoading() = callScreen.hideDigitalHumanLoading()
        override fun updateVisionControls() = callScreen.updateVisionControls()
        override fun invalidateMediaControls() = callScreen.invalidateMediaControls()
        override fun setAgentState(stage: Int) = callScreen.setAgentState(stage)
        override fun setCallStatus(value: String?) = callScreen.setCallStatus(value)
        override fun addSubtitle(item: JSONObject?) = callScreen.addSubtitle(item)
        override fun setTrialCountdown(value: String) = callScreen.setTrialCountdown(value)
        override fun prepareRelease() = callScreen.prepareRelease()
        override fun clearCallViews() = callScreen.clearCallViews()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.setStatusBarColor(Color.rgb(20, 17, 28))
        window.setNavigationBarColor(Color.rgb(16, 17, 28))
        state = UiState(AppSettings.load(this))
        if (state.settings.realtime || state.settings.character != 0) {
            state.settings.realtime = false
            state.settings.selectCharacter(0)
        }
        session = SessionController(this, sessionCallbacks)
        homeScreen = HomeScreen(this, state, navigation)
        modelSettingsScreen = ModelSettingsScreen(this, state, navigation)
        settingsScreen = SettingsScreen(this, state, navigation, modelSettingsScreen)
        callScreen = CallScreen(this, state, navigation, callControls)
        state.root = FrameLayout(this)
        state.root!!.setBackgroundColor(Color.rgb(16, 17, 28))
        setContentView(state.root)
        homeScreen.showHome()
    }

    private fun showCallSettings() {
        if (!session.calling || state.callRoot != null) return
        state.callRoot = state.root
        state.root = FrameLayout(this)
        state.root!!.setBackgroundColor(Color.rgb(24, 23, 31))
        state.callRoot!!.addView(state.root, FrameLayout.LayoutParams(-1, -1))
        state.draft = state.settings.copy()
        settingsScreen.showSettings()
    }

    private fun closeCallSettings() {
        if (state.callRoot == null) return
        state.configurationPages.clear()
        state.configurationBindings.clear()
        state.callRoot!!.removeView(state.root)
        state.root = state.callRoot
        state.callRoot = null
        state.screen = "call"
    }

    public override fun onBackPressed() {
        if ("call" == state.screen) session.endCall()
        else if ("settings" == state.screen) {
            if (state.callRoot != null) closeCallSettings() else homeScreen.showHome()
        } else if (("characterConfig" == state.screen || "mcp" == state.screen || "avatar" == state.screen))
            if ("avatar" == state.screen && !state.draft.realtime) settingsScreen.showCharacterConfig() else settingsScreen.showSettings()
        else super.onBackPressed()
    }

    private fun confirmSettings() {
        state.draft.otherLanguages = AppSettings.isOtherLanguage(state.draft.character)
        val restart =
            state.callRoot != null &&
                (settingsScreen.agentConfigChanged(state.settings, state.draft) || session.agentRestartFailed)
        val noiseChanged = state.settings.aiNoise != state.draft.aiNoise
        if (state.callRoot != null && noiseChanged && !session.applyNoiseReduction(state.draft.aiNoise))
            return
        val previous = state.settings
        state.settings = state.draft.copy()
        state.settings.save(this)
        if (state.callRoot != null) {
            closeCallSettings()
            session.refreshCallSettings()
            callScreen.refreshCallSettings(previous)
            if (restart) {
                callScreen.clearSubtitles()
                session.restartAgent(session.generation, state.settings.copy(), session.visionStreamType)
            }
        } else homeScreen.showHome()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        results: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, results)
        when (requestCode) {
            40 -> if (results.isNotEmpty() && results[0] == PackageManager.PERMISSION_GRANTED)
                session.beginCall()
            else Toast.makeText(this, "需要麦克风权限才能通话", Toast.LENGTH_LONG).show()
            41 -> session.onCameraPermissionResult(results)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        session.onActivityResult(requestCode, resultCode, data)
    }

    override fun onResume() {
        super.onResume()
        if (session.calling) session.updateTrialCountdown()
    }

    override fun onDestroy() {
        session.destroy()
        super.onDestroy()
    }
}
