package com.byteplus.voicechatdemo.config

import android.content.Context
import android.content.SharedPreferences
import io.mockk.*
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class AppSettingsTest {
    private fun context(saved: String): Context {
        val preferences = mockk<SharedPreferences>()
        val context = mockk<Context>()
        every { context.getSharedPreferences("demo_settings", Context.MODE_PRIVATE) } returns preferences
        every { preferences.getString("settings", "") } returns saved
        return context
    }

    @Test fun testSelectCharacter_AllRolesHaveSupportedVoices_BitsUT() {
        for (index in 0..19) {
            val settings = AppSettings().apply { webSearch = true }
            settings.selectCharacter(index)
            assertEquals(index, settings.character)
            assertEquals(AppSettings.isOtherLanguage(index), settings.otherLanguages)
            assertFalse(settings.webSearch)
            assertFalse(TtsVoices.id(settings.ttsProvider, index, settings.voiceType).isEmpty())
            assertEquals(AppSettings.languageFor(index), settings.asrLanguage())
            assertEquals(if (index == 7) "yue-CN" else settings.asrLanguage(), settings.ttsLanguage())
        }
    }

    @Test fun testSelectCharacter_InvalidIndexDoesNotChangeSettings_BitsUT() {
        val settings = AppSettings()
        val before = settings.toJson().toString()
        settings.selectCharacter(-1)
        settings.selectCharacter(20)
        assertEquals(before, settings.toJson().toString())
    }

    @Test fun testSelectCharacter_ItalianHelperUsesOpenAiAlloy_BitsUT() {
        val settings = AppSettings().apply { selectCharacter(18) }

        assertEquals(TtsVoices.OPENAI, settings.ttsProvider)
        assertEquals("Alloy", settings.voiceType)
    }

    @Test fun testCopy_PreservesSessionOnlyFieldsAndSeparatesScalarChanges_BitsUT() {
        val original = AppSettings().apply {
            llmModel = "Custom"
            llmCustomModelName = "test-model"
            llmCustomUrl = "https://example.com/chat"
            llmCustomKey = "test-key"
            asrModel = "AI Gateway"
            asrGatewayUrl = "wss://example.com/asr"
            asrGatewayKey = "test-asr-key"
            asrGatewayExtraData = "{\"language\":\"en\"}"
            asrGatewayExtraHeader = "{\"X-Test\":\"asr\"}"
            ttsProvider = TtsVoices.GATEWAY
            voiceType = "test-voice"
            gatewayUrl = "wss://example.com/tts"
            gatewayKey = "test-tts-key"
            gatewayVoice = "test-voice"
            gatewayPitch = "1"
            gatewaySpeed = "2"
            gatewayVolume = "3"
            gatewayExtraData = "{\"codec\":\"pcm\"}"
            gatewayExtraHeader = "{\"X-Test\":\"tts\"}"
        }
        val copy = original.copy()
        for (field in AppSettings::class.java.declaredFields.filter {
            !java.lang.reflect.Modifier.isStatic(it.modifiers) && it.name != "mcp"
        }) {
            field.isAccessible = true
            assertEquals(field.name, field.get(original), field.get(copy))
        }
        copy.prompt = "edited"
        assertNotEquals(original.prompt, copy.prompt)
        assertNotSame(original, copy)
    }

    @Test fun testToJson_DoesNotPersistTemporaryCredentials_BitsUT() {
        val settings = AppSettings().apply {
            llmModel = "Custom"
            llmCustomKey = "test-secret"
            asrModel = "AI Gateway"
            asrGatewayKey = "test-secret"
            ttsProvider = TtsVoices.GATEWAY
            gatewayKey = "test-secret"
            gatewayUrl = "wss://example.com"
            voiceType = "temporary-voice"
        }
        val json = settings.toJson()
        assertFalse(json.toString().contains("test-secret"))
        assertFalse(json.has("gatewayUrl"))
        assertEquals("", json.getString("voiceType"))
        assertEquals("Seed ASR 2.0", json.getString("asrModel"))
        assertEquals(AppSettings().llmModel, json.getString("llmModel"))
    }

    @Test fun testLoad_EmptyAndMalformedJsonUseDefaults_BitsUT() {
        for (saved in listOf("", "{invalid")) {
            assertEquals(AppSettings().toJson().toString(), AppSettings.load(context(saved)).toJson().toString())
        }
    }

    @Test fun testLoad_ClampsCharacterAndMigratesLegacyValues_BitsUT() {
        assertEquals(0, AppSettings.load(context("{\"character\":-3}")).character)
        assertEquals(19, AppSettings.load(context("{\"character\":99}")).character)
        val settings = AppSettings.load(context(JSONObject()
            .put("character", 3).put("voiceType", "Mira")
            .put("avatarRole", "Please select a vendor")
            .put("prompt", "You are an all-around super assistant.").toString()))
        val korean = AppSettings().apply { selectCharacter(3) }
        assertEquals(korean.voiceType, settings.voiceType)
        assertEquals("None", settings.avatarRole)
        assertEquals(AppSettings().prompt, settings.prompt)
        assertEquals(
            AppSettings().llmModel,
            AppSettings.load(context("{\"llmModel\":\"ByteDance-Seed-1.6-flash | 250715\"}")).llmModel,
        )
    }

    @Test fun testSave_WritesSettingsAndAppliesEditor_BitsUT() {
        val context = mockk<Context>()
        val preferences = mockk<SharedPreferences>()
        val editor = mockk<SharedPreferences.Editor>()
        val saved = slot<String>()
        every { context.getSharedPreferences("demo_settings", Context.MODE_PRIVATE) } returns preferences
        every { preferences.edit() } returns editor
        every { editor.putString("settings", capture(saved)) } returns editor
        every { editor.apply() } just Runs
        val settings = AppSettings().apply { subtitle = true; interruption = false }
        settings.save(context)
        val loaded = AppSettings.load(context(saved.captured))
        assertTrue(loaded.subtitle)
        assertFalse(loaded.interruption)
        verify(exactly = 1) { editor.apply() }
    }
}
