package com.byteplus.voicechatdemo.ui

import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso.onView
import androidx.test.espresso.assertion.ViewAssertions.*
import androidx.test.espresso.matcher.ViewMatchers.*
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.byteplus.voicechatdemo.MainActivity
import com.byteplus.voicechatdemo.Navigation
import com.byteplus.voicechatdemo.UiState
import com.byteplus.voicechatdemo.config.AppSettings
import org.json.JSONObject
import org.junit.After
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class CallScreenUiTest {
    private lateinit var scenario: ActivityScenario<MainActivity>
    private lateinit var screen: CallScreen

    // No RTC engine, network request, capture or permission prompt is started.
    private val controls = object : CallScreen.Controls {
        override val calling = true
        override val muted = false
        override val cameraEnabled = false
        override val backCamera = false
        override val screenEnabled = false
        override val remoteVideoUser: String? = null
        override val callSession = JSONObject().put("userId", "test-user")
        override val agentStartConfirmed = true
        override val agentJoined = true
        override val agentStage = -1
        override fun toggleMicrophone() = Unit
        override fun toggleCamera() = Unit
        override fun toggleScreen() = Unit
        override fun endCall() = Unit
        override fun switchCamera() = false
        override fun isAgentUser(userId: String?) = userId == "RobotMan_"
    }

    @Before fun setUp() {
        scenario = ActivityScenario.launch(MainActivity::class.java)
        scenario.onActivity { activity ->
            val state = MainActivity::class.java.getDeclaredField("state")
                .apply { isAccessible = true }.get(activity) as UiState
            val navigation = MainActivity::class.java.getDeclaredField("navigation")
                .apply { isAccessible = true }.get(activity) as Navigation
            state.settings = AppSettings().apply { subtitle = true }
            screen = CallScreen(activity, state, navigation, controls)
            screen.showCall("AI preparing...")
        }
    }

    @After fun tearDown() {
        scenario.onActivity { screen.prepareRelease(); screen.clearCallViews() }
        scenario.close()
    }

    private fun subtitle(user: String, text: String, complete: Boolean = false): JSONObject =
        JSONObject().put("userId", user).put("text", text).put("roundId", "test-round").put("paragraph", complete)

    @Test fun statusAndCountdownAreRendered() {
        onView(withText("AI preparing...")).check(matches(isDisplayed()))
        scenario.onActivity {
            screen.setCallStatus("Test connected")
            screen.setTrialCountdown("Free trial duration: 29:59")
        }
        onView(withText("Test connected")).check(matches(isDisplayed()))
        onView(withText("Free trial duration: 29:59")).check(matches(isDisplayed()))
    }

    @Test fun agentSubtitleChunksMergeIntoOneBubble() {
        scenario.onActivity {
            screen.addSubtitle(subtitle("RobotMan_", "Hello"))
            screen.addSubtitle(subtitle("RobotMan_", " world", true))
        }
        onView(withText("Hello world")).check(matches(isDisplayed()))
        onView(withText("Hello")).check(doesNotExist())
    }

    @Test fun userSubtitleReplacesPartialTextAndIgnoresOtherUsers() {
        scenario.onActivity {
            screen.addSubtitle(subtitle("test-user", "Partial"))
            screen.addSubtitle(subtitle("test-user", "Final transcript", true))
            screen.addSubtitle(subtitle("other-user", "Must not appear"))
            screen.addSubtitle(subtitle("RobotMan_", ""))
        }
        onView(withText("Final transcript")).check(matches(isDisplayed()))
        onView(withText("ME")).check(matches(isDisplayed()))
        onView(withText("Partial")).check(doesNotExist())
        onView(withText("Must not appear")).check(doesNotExist())
    }
}
