package com.byteplus.voicechatdemo.ui

import android.graphics.Color
import com.byteplus.voicechatdemo.UiState
import com.byteplus.voicechatdemo.config.AppSettings
import io.mockk.*
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

class SettingsScreenTest {
    private lateinit var screen: SettingsScreen

    @Before fun setUp() {
        mockkStatic(Color::class)
        every { Color.rgb(any<Int>(), any<Int>(), any<Int>()) } answers {
            (0xff shl 24) or (firstArg<Int>() shl 16) or (secondArg<Int>() shl 8) or thirdArg<Int>()
        }
        val state = UiState(AppSettings())
        val models = ModelSettingsScreen(mockk(), state, mockk())
        screen = SettingsScreen(mockk(), state, mockk(), models)
    }

    @After fun tearDown() = unmockkAll()

    @Test fun testAgentConfigChanged_LocalOnlySettingsDoNotRestartAgent_BitsUT() {
        val before = AppSettings()
        val after = before.copy().apply { subtitle = true; aiNoise = false }
        assertFalse(screen.agentConfigChanged(before, before.copy()))
        assertFalse(screen.agentConfigChanged(before, after))
    }

    @Test fun testAgentConfigChanged_PromptModelAndInterruptionRequireRestart_BitsUT() {
        val before = AppSettings()
        for (change in listOf<(AppSettings) -> Unit>(
            { it.prompt = "test-prompt" }, { it.llmModel = "Custom" },
            { it.interruption = false }, { it.realtime = true }, { it.webSearch = true }
        )) {
            val after = before.copy().also(change)
            assertTrue(screen.agentConfigChanged(before, after))
        }
    }

    @Test fun testAgentConfigChanged_InMemoryCredentialsRequireRestart_BitsUT() {
        val before = AppSettings()
        for (name in listOf("gatewayUrl", "gatewayKey", "gatewayVoice", "gatewayPitch",
            "gatewaySpeed", "gatewayVolume", "gatewayExtraData", "gatewayExtraHeader",
            "asrGatewayUrl", "asrGatewayKey", "asrGatewayExtraData", "asrGatewayExtraHeader",
            "llmCustomModelName", "llmCustomUrl", "llmCustomKey")) {
            val after = before.copy()
            AppSettings::class.java.getDeclaredField(name).apply { isAccessible = true }.set(after, "test-value")
            assertTrue(name, screen.agentConfigChanged(before, after))
        }
    }
}
