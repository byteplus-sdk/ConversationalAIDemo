package com.byteplus.voicechatdemo.session

import android.util.Log
import com.byteplus.voicechatdemo.config.AppSettings
import com.byteplus.voicechatdemo.config.TtsVoices
import io.mockk.*
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

class AgentControllerTest {
    private val session = JSONObject().put("appId", "test-app").put("roomId", "test-room")
        .put("userId", "test-user").put("taskId", "test-task")
    private val body = slot<JSONObject>()

    @Before fun setUp() {
        mockkObject(SessionBackend)
        mockkStatic(Log::class)
        every { Log.d(any(), any()) } returns 0
        every { Log.e(any(), any()) } returns 0
        every { SessionBackend.request("POST", any(), capture(body), any()) } returns JSONObject().put("Result", "ok")
    }

    @After fun tearDown() = unmockkAll()

    private fun start(settings: AppSettings = AppSettings()): JSONObject {
        AgentController.start(session, settings, 1)
        return body.captured
    }

    @Test fun testStart_DefaultCascadeBuildsRtcAgentAndVisionConfig_BitsUT() {
        val request = start()
        assertEquals("test-app", request.getString("AppId"))
        assertEquals("test-room", request.getString("RoomId"))
        assertEquals("test-task", request.getString("TaskId"))
        assertEquals("voicechat", request.getString("CallType"))
        val agent = request.getJSONObject("AgentConfig")
        assertEquals("RobotMan_", agent.getString("UserID"))
        assertEquals("test-user", agent.getJSONArray("TargetUserID").getString(0))
        val config = request.getJSONObject("Config")
        val llm = config.getJSONObject("LLMConfig")
        assertEquals("BytePlus", llm.getString("Provider"))
        assertEquals("disabled", llm.getString("ThinkingType"))
        assertTrue(llm.getJSONObject("VisionConfig").getBoolean("Enable"))
        assertEquals(1, llm.getJSONObject("VisionConfig").getJSONObject("SnapshotConfig").getInt("StreamType"))
        assertEquals(0, config.getInt("InterruptMode"))
        assertEquals(1, config.getJSONObject("SubtitleConfig").getInt("SubtitleMode"))
        assertFalse(config.getJSONObject("AvatarConfig").getBoolean("Enabled"))
        assertEquals("seed-tts-2.0", config.getJSONObject("TTSConfig").getJSONObject("ProviderParams").getString("resourceId"))
        verify(exactly = 1) { SessionBackend.request("POST", match { it!!.contains("Brief=start") }, any(), false) }
    }

    @Test fun testStart_SeedTts1UsesCumulativeSubtitleMode_BitsUT() {
        val settings = AppSettings().apply { selectCharacter(7) }
        val subtitle = start(settings).getJSONObject("Config").getJSONObject("SubtitleConfig")
        assertEquals(0, subtitle.getInt("SubtitleMode"))
    }

    @Test fun testStart_AmazonTtsUsesFastSubtitleMode_BitsUT() {
        val settings =
            AppSettings().apply {
                ttsProvider = TtsVoices.AMAZON
                voiceType = "Matthew"
            }
        val subtitle = start(settings).getJSONObject("Config").getJSONObject("SubtitleConfig")

        assertEquals(1, subtitle.getInt("SubtitleMode"))
    }

    @Test fun testStart_EditableTtsUsesWebModelsAndServerCredentials_BitsUT() {
        for (group in listOf(TtsVoices.MINIMAX, TtsVoices.ELEVENLABS)) {
            for (character in 0..19) {
                val voices = TtsVoices.options(group, character)
                if (voices.isEmpty()) continue
                val settings = AppSettings().apply {
                    selectCharacter(character)
                    ttsProvider = group
                    voiceType = voices[0][0]
                }
                val config = start(settings).getJSONObject("Config")
                val tts = config.getJSONObject("TTSConfig")
                val params = tts.getJSONObject("ProviderParams")
                assertEquals(voices[0][1], params.getString("VoiceID"))
                assertFalse(params.has("APIKey"))
                assertFalse(params.has("URL"))
                if (group == TtsVoices.MINIMAX) {
                    assertEquals("minimax_bidirection", tts.getString("Provider"))
                    assertEquals("speech-2.8-turbo", params.getString("Model"))
                    assertEquals(TtsVoices.minimaxLanguage(character), params.getString("Language"))
                    assertFalse(params.has("ModelID"))
                } else {
                    assertEquals("Elevenlabs", tts.getString("Provider"))
                    assertEquals("eleven_flash_v2_5", params.getString("ModelID"))
                    assertFalse(params.has("Model"))
                    if (AppSettings.isOtherLanguage(character)) {
                        assertEquals(AppSettings.languageFor(character).substringBefore("-"), params.getString("Language"))
                    } else {
                        assertFalse(params.has("Language"))
                    }
                }
                assertEquals(1, config.getJSONObject("SubtitleConfig").getInt("SubtitleMode"))
            }
        }
    }

    @Test fun testStart_SelectedLanguageSeedAsrUsesStreamModeOne_BitsUT() {
        for (character in listOf(3) + (8..19)) {
            val settings =
                AppSettings().apply {
                    selectCharacter(character)
                    asrModel = "Seed ASR 2.0"
                }
            val streamMode =
                start(settings)
                    .getJSONObject("Config")
                    .getJSONObject("ASRConfig")
                    .getJSONObject("ProviderParams")
                    .getInt("StreamMode")

            assertEquals(character.toString(), 1, streamMode)
        }
        for (character in listOf(0, 7)) {
            val settings = AppSettings().apply { selectCharacter(character) }
            val streamMode =
                start(settings)
                    .getJSONObject("Config")
                    .getJSONObject("ASRConfig")
                    .getJSONObject("ProviderParams")
                    .getInt("StreamMode")

            assertEquals(character.toString(), 2, streamMode)
        }
    }

    @Test fun testStart_RealtimeVoiceAndPromptAreValidated_BitsUT() {
        val settings = AppSettings().apply { realtime = true; voiceType = "alloy"; prompt = "  " + "x".repeat(2100) + "  " }
        val request = start(settings)
        assertEquals("realtime", request.getString("CallType"))
        assertEquals("alloy", request.getJSONObject("LLMConfig").getString("Voice"))
        assertEquals(2000, request.getJSONObject("LLMConfig").getString("Instructions").length)
        assertFalse(request.has("Config"))
        settings.voiceType = "invalid"
        assertThrows(IllegalArgumentException::class.java) { start(settings) }
    }

    @Test fun testStart_CustomLlmTrimsSessionCredentials_BitsUT() {
        val request = start(AppSettings().apply {
            llmModel = "Custom"; llmCustomModelName = " test-model "
            llmCustomUrl = " https://example.com/chat "; llmCustomKey = " test-key "
        })
        val llm = request.getJSONObject("Config").getJSONObject("LLMConfig")
        assertEquals("CustomLLM", llm.getString("Mode"))
        assertEquals("test-model", llm.getString("ModelName"))
        assertEquals("https://example.com/chat", llm.getString("Url"))
        assertEquals("test-key", llm.getString("APIKey"))
        assertFalse(llm.getJSONObject("VisionConfig").getBoolean("Enable"))
    }

    @Test fun testStart_McpAndWebSearchDisableVision_BitsUT() {
        val config = start(AppSettings().apply {
            webSearch = true; interruption = false; deepThinking = true
            mcp = JSONArray().put(JSONObject().put("name", "test_tool").put("url", "http://example.com/sse"))
        }).getJSONObject("Config")
        val llm = config.getJSONObject("LLMConfig")
        assertEquals("test_tool", llm.getJSONArray("MCP").getJSONObject(0).getString("Name"))
        assertEquals("http://example.com/sse", llm.getJSONArray("MCP").getJSONObject(0).getString("URL"))
        assertFalse(llm.getJSONObject("VisionConfig").getBoolean("Enable"))
        assertEquals("enabled", llm.getString("ThinkingType"))
        assertTrue(config.getJSONObject("WebSearchAgentConfig").getBoolean("Enable"))
        assertEquals(1, config.getInt("InterruptMode"))
    }

    @Test fun testStart_RejectsDuplicateAndTooManyMcpServices_BitsUT() {
        val item = JSONObject().put("name", "test_tool").put("url", "https://example.com/sse")
        for (count in listOf(2, 11)) {
            val settings = AppSettings().apply { mcp = JSONArray().apply { repeat(count) { put(item) } } }
            assertThrows(IllegalArgumentException::class.java) { start(settings) }
        }
        verify(exactly = 0) { SessionBackend.request(any(), any(), any(), any()) }
    }

    @Test fun testStart_GatewayBuildsExtraObjectsAndNumericParameters_BitsUT() {
        val config = start(AppSettings().apply {
            asrModel = "AI Gateway"; asrGatewayUrl = "wss://example.com/asr"; asrGatewayKey = "asr-test-key"
            ttsProvider = TtsVoices.GATEWAY
            gatewayUrl = "wss://example.com/tts"; gatewayKey = "tts-test-key"; gatewayVoice = "test-voice"
            gatewaySpeed = "1.5"; gatewayExtraHeader = "{\"X-Test\":\"value\"}"
        }).getJSONObject("Config")
        assertEquals("ai_gateway", config.getJSONObject("ASRConfig").getString("Provider"))
        val params = config.getJSONObject("TTSConfig").getJSONObject("ProviderParams")
        assertEquals("test-voice", params.getString("Voice"))
        assertEquals(1.5, params.getDouble("OutputAudioSpeedRate"), 0.0)
        assertFalse(params.has("OutputAudioPitchRate"))
        assertEquals("value", params.getJSONObject("ExtraHeader").getString("X-Test"))
    }

    @Test fun testStart_RejectsNonFiniteGatewayNumberAndUnknownModel_BitsUT() {
        assertThrows(IllegalArgumentException::class.java) { start(AppSettings().apply { llmModel = "unknown" }) }
        assertThrows(IllegalArgumentException::class.java) { start(AppSettings().apply {
            ttsProvider = TtsVoices.GATEWAY; gatewayUrl = "wss://example.com"; gatewayKey = "test-key"
            gatewayVoice = "test-voice"; gatewaySpeed = "NaN"
        }) }
        verify(exactly = 0) { SessionBackend.request(any(), any(), any(), any()) }
    }

    @Test fun testStart_SeedOneDisablesSubtitles_BitsUT() {
        val config = start(AppSettings().apply { ttsProvider = TtsVoices.SEED_1; voiceType = "Luna" }).getJSONObject("Config")
        assertEquals(0, config.getJSONObject("SubtitleConfig").getInt("SubtitleMode"))
    }

    @Test fun testValidateCustomLlmUrl_ValidHttpsAndInvalidEndpoints_BitsUT() {
        AgentController.validateCustomLlmUrl(" https://example.com/v1/chat?q=1 ")
        for (url in listOf("http://example.com", "https://user:pass@example.com", "https://example.com#fragment", "https:///chat")) {
            assertThrows(url, IllegalArgumentException::class.java) { AgentController.validateCustomLlmUrl(url) }
        }
    }

    @Test fun testGatewayObject_EmptyObjectsAndHeaderValidation_BitsUT() {
        assertEquals(0, AgentController.gatewayObject(" ", false)!!.length())
        assertEquals(1, AgentController.gatewayObject("{\"nested\":{\"a\":1}}", false)!!.length())
        assertEquals("value", AgentController.gatewayObject("{\"X-Test\":\"value\"}", true)!!.getString("X-Test"))
        for (json in listOf("{\"Bad Header\":\"value\"}", "{\"X-Test\":1}", "{\"X-Test\":\"a\\nb\"}", "{\"X-Test\":\"a\\rb\"}")) {
            assertThrows(IllegalArgumentException::class.java) { AgentController.gatewayObject(json, true) }
        }
        assertThrows(JSONException::class.java) { AgentController.gatewayObject("[]", false) }
    }

    @Test fun testVisionEnabled_AllowsMcpButRejectsUnsupportedModes_BitsUT() {
        assertTrue(AgentController.visionEnabled(AppSettings()))
        assertTrue(AgentController.visionEnabled(AppSettings().apply { mcp.put(JSONObject()) }))
        for (settings in listOf(
            AppSettings().apply { realtime = true }, AppSettings().apply { webSearch = true },
            AppSettings().apply { llmModel = "Custom" }
        )) assertFalse(AgentController.visionEnabled(settings))
    }

    @Test fun testSelectedAvatar_RequiresSelection_BitsUT() {
        assertFalse(AgentController.selectedAvatar(AppSettings()))
        assertFalse(AgentController.selectedAvatar(AppSettings().apply { avatarRole = "Please select a vendor" }))
        assertTrue(AgentController.selectedAvatar(AppSettings().apply { avatarRole = "My AI Avatar" }))
    }

    @Test fun testStop_PropagatesProxyFailureAndPreservesSessionIdentity_BitsUT() {
        AgentController.stop(session, true)
        assertEquals("test-task", body.captured.getString("TaskId"))
        assertEquals("realtime", body.captured.getString("CallType"))
        verify { SessionBackend.request("POST", match { it!!.contains("Brief=stop") }, any(), true) }
        every { SessionBackend.request(any(), any(), any(), any()) } returns JSONObject().put("Result", "failed")
        assertThrows(IllegalStateException::class.java) { AgentController.stop(session, false) }
    }
}
