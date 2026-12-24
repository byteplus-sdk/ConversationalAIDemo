package com.byteplus.voicechatdemo.session

import android.util.Log
import com.byteplus.voicechatdemo.BuildConfig
import com.byteplus.voicechatdemo.config.AppSettings
import com.byteplus.voicechatdemo.config.TtsVoices
import java.net.URI
import java.util.HashSet
import java.util.Locale
import java.util.regex.Pattern
import org.json.JSONArray
import org.json.JSONObject

internal object AgentController {
    private val TAG get() = SessionBackend.TAG
    private val GPT_OPENAI_URL: String = "https://gpt-i18n.byteintl.net/gpt/openapi/online/v2/crawl"
    private val MCP_NAME: Pattern = Pattern.compile("[\\p{L}\\p{N}_-]{1,64}")
    private val HEADER_NAME: Pattern = Pattern.compile("[!#$%&'*+.^_`|~0-9A-Za-z-]+")
    private val MODELS: Array<String> =
        arrayOf<String>(
            "Dola-Seed-2.1-turbo | 260628",
            "Dola-Seed-2.0-pro | 260328",
            "Dola-Seed-2.0-mini | 260215",
        )

    fun visionEnabled(settings: AppSettings): Boolean {
        if (settings.realtime || settings.webSearch) {
            return false
        }
        return (java.util.Arrays.asList<String?>(*MODELS)!!.contains(settings.llmModel) ||
            "GPT-4o" == settings.llmModel ||
            "GPT-5.1" == settings.llmModel ||
            "Gemini-3.5-flash-lite" == settings.llmModel)
    }

    @Throws(Exception::class)
    fun start(session: JSONObject?, settings: AppSettings, visionStreamType: Int) {
        val agent =
            JSONObject()
                .put("TargetUserID", JSONArray().put(session!!.getString("userId")))
                .put("UserID", "RobotMan_")
                .put("EnableConversationStateCallback", true)
                .put("WelcomeMessage", if (settings.welcome == null) "" else settings.welcome)
        val body =
            base(session)!!.put("UserId", session!!.getString("userId")).put("AgentConfig", agent)
        if (settings.realtime) {
            val voice = settings.voiceType
            if (
                !java.util.Arrays.asList<String?>(
                        "alloy",
                        "ash",
                        "ballad",
                        "coral",
                        "echo",
                        "sage",
                        "shimmer",
                        "verse",
                    )!!
                    .contains(voice)
            ) {
                Log.e(TAG, "[VoiceChatDemo] Select a supported voice for Realtime mode.")
                throw IllegalArgumentException("端到端模式请选择支持的 Realtime 音色")
            }
            body!!.put(
                "LLMConfig",
                JSONObject()
                    .put("Provider", "gpt-openai")
                    .put("Voice", voice)
                    .put("Instructions", phrase(settings.prompt, "You are a helpful assistant."))
                    .put("Url", ""),
            )
            if (selectedAvatar(settings)) body!!.put("AvatarConfig", avatar(settings))
        } else {
            val openAi = "GPT-4o" == settings.llmModel || "GPT-5.1" == settings.llmModel
            val google = ("Gemini-3.5-flash-lite" == settings.llmModel)
            val custom = "Custom" == settings.llmModel
            val model = java.util.Arrays.asList<String?>(*MODELS)!!.indexOf(settings.llmModel)
            if (!openAi && !google && !custom && model < 0) {
                Log.e(TAG, "[VoiceChatDemo] Unsupported LLM model.")
                throw IllegalArgumentException("不支持的模型")
            }
            val systemMessages = JSONArray()
            if (settings.prompt != null && !settings.prompt.trim({ it <= ' ' }).isEmpty()) {
                systemMessages.put(phrase(settings.prompt, ""))
            }
            val llm =
                JSONObject()
                    .put("SystemMessages", systemMessages)
                    .put("VisionConfig", JSONObject().put("Enable", false))
            if (openAi) {
                llm!!
                    .put("Provider", "GPT-OpenAI")
                    .put("Url", GPT_OPENAI_URL)
                    .put(
                        "ModelName",
                        if ("GPT-5.1" == settings.llmModel) "gpt-5.1-2025-11-13"
                        else "gpt-4o-2024-11-20",
                    )
                    .put("APIKey", "")
                    .put("UserMessages", JSONArray())
            } else if (google) {
                llm!!
                    .put("Provider", "Google")
                    .put("Url", "https://generativelanguage.googleapis.com/v1beta/models")
                    .put("ModelName", settings.llmModel.lowercase(Locale.ROOT))
                    .put("APIKey", "")
                    .put("UserMessages", JSONArray())
                    .put("maxTokens", 1024)
            } else if (custom) {
                validateCustomLlmUrl(settings.llmCustomUrl)
                if (
                    (settings.llmCustomModelName.trim({ it <= ' ' }).isEmpty() ||
                        settings.llmCustomKey.trim({ it <= ' ' }).isEmpty())
                ) {
                    Log.e(TAG, "[VoiceChatDemo] Custom LLM requires a model name and API key.")
                    throw IllegalArgumentException("Custom LLM 需要 Model Name 和 API Key")
                }
                llm!!
                    .put("Mode", "CustomLLM")
                    .put("ModelName", settings.llmCustomModelName.trim({ it <= ' ' }))
                    .put("Url", settings.llmCustomUrl.trim({ it <= ' ' }))
                    .put("APIKey", settings.llmCustomKey.trim({ it <= ' ' }))
            } else {
                llm!!
                    .put("Provider", "BytePlus")
                    .put("ClientModelName", settings.llmModel)
                    .put("APIKey", "")
                    .put("ThinkingType", if (settings.deepThinking) "enabled" else "disabled")
            }
            if ((model >= 0 || custom) && settings.mcp != null && settings.mcp.length() > 0) {
                if (settings.mcp.length() > 10) {
                    Log.e(TAG, "[VoiceChatDemo] Configure no more than 10 MCP services.")
                    throw IllegalArgumentException("最多配置 10 个 MCP 服务")
                }
                val mcp = JSONArray()
                val names = HashSet<String?>()
                for (i in 0 until settings.mcp.length()) {
                    val item = settings.mcp.getJSONObject(i)
                    val name = item!!.optString("name")
                    val url = item!!.optString("url")
                    if (
                        !MCP_NAME.matcher(name)!!.matches() ||
                            !names.add(name) ||
                            !(url!!.startsWith("https://") || url!!.startsWith("http://"))
                    ) {
                        Log.e(TAG, "[VoiceChatDemo] MCP names must be valid and unique, and URLs must use HTTP or HTTPS.")
                        throw IllegalArgumentException("MCP 名称需唯一且 URL 必须为 HTTP 或 HTTPS")
                    }
                    mcp.put(
                        JSONObject()
                            .put("Name", name)
                            .put("URL", url)
                            .put("ComfortWords", "Processing your request")
                    )
                }
                llm!!.put("MCP", mcp)
            }
            if (visionEnabled(settings)) {
                llm!!.put(
                    "VisionConfig",
                    JSONObject()
                        .put("Enable", true)
                        .put(
                            "SnapshotConfig",
                            JSONObject()
                                .put("StreamType", visionStreamType)
                                .put("Height", 480)
                                .put("Interval", 1000)
                                .put("ImagesLimit", 1),
                        ),
                )
            }
            val parts =
                JSONObject()
                    .put("ASRConfig", asr(settings))
                    .put("LLMConfig", llm)
                    .put("TTSConfig", tts(settings))
                    .put(
                        "AvatarConfig",
                        if (selectedAvatar(settings)) avatar(settings)
                        else JSONObject().put("Enabled", false),
                    )
                    .put("InterruptMode", if (settings.interruption) 0 else 1)
            parts!!.put(
                "SubtitleConfig",
                JSONObject()
                    .put("SubtitleMode", subtitleMode(settings))
                    .put("DisableRTSSubtitle", false),
            )
            if ((model >= 0 || custom) && settings.webSearch) {
                parts!!.put(
                    "WebSearchAgentConfig",
                    JSONObject()
                        .put("Enable", true)
                        .put(
                            "ParamsString",
                            JSONObject()
                                .put("bot_id", "7569837916755592709")
                                .put("stream", true)
                                .toString(),
                        )
                        .put("APIKey", "")
                        .put("FunctionName", "web_search")
                        .put(
                            "FunctionDescription",
                            "Used to query time-sensitive information, such as today's weather or the latest news events.",
                        )
                        .put("ComfortWords", "Searching online for you, please wait a moment."),
                )
            }
            body!!.put("Config", parts)
        }
        proxyAction("start", settings.realtime, body)
    }

    @Throws(Exception::class)
    private fun asr(settings: AppSettings): JSONObject? {
        val language = settings.asrLanguage()
        if (
            ("Google Speech-to-Text v1" == settings.asrModel ||
                "Google Speech-to-Text v2" == settings.asrModel)
        ) {
            val googleLanguage = if (settings.character == 7) "yue-Hant-HK" else language
            val v2 = "Google Speech-to-Text v2" == settings.asrModel
            val params =
                if (v2) JSONObject().put("LanguageCodes", JSONArray().put(googleLanguage))
                else JSONObject().put("Language", googleLanguage)
            return JSONObject()
                .put("Provider", if (v2) "GoogleV2" else "Google")
                .put("ProviderParams", params!!.put("Model", if (v2) "chirp_2" else "latest_long"))
        }
        if ("AWS Transcribe" == settings.asrModel) {
            return JSONObject()
                .put("Provider", "amazon")
                .put(
                    "ProviderParams",
                    JSONObject().put("Region", "us-west-2").put("Language", language),
                )
        }
        if ("AI Gateway" == settings.asrModel) {
            return JSONObject()
                .put("Provider", "ai_gateway")
                .put(
                    "ProviderParams",
                    gatewayParams(
                        settings.asrGatewayUrl,
                        settings.asrGatewayKey,
                        settings.asrGatewayExtraData,
                        settings.asrGatewayExtraHeader,
                    ),
                )
        }
        val params = JSONObject().put("Mode", "SeedASR").put("Language", language)
        if ("Seed ASR 1.0" == settings.asrModel || "Custom" == settings.asrModel) {
            params!!
                .put("ApiResourceId", "volc.bigasr.sauc.duration")
                .put(
                    "StreamMode",
                    if (
                        AppSettings.isOtherLanguage(settings.character) &&
                            settings.character != 7 &&
                            settings.character != 19
                    ) 1 else 0,
                )
        } else if (
            ("Seed ASR 2.0" == settings.asrModel || "BytePlus ModelArk" == settings.asrModel)
        ) {
            params!!
                .put("ApiResourceId", "volc.seedasr.sauc.duration")
                .put(
                    "StreamMode",
                    if (
                        AppSettings.isOtherLanguage(settings.character) &&
                            settings.character != 7
                    ) 1 else 2,
                )
                .put("enable_nonstream", true)
        } else {
            Log.e(TAG, "[VoiceChatDemo] Unsupported ASR model.")
            throw IllegalArgumentException("不支持的 ASR 模型")
        }
        return JSONObject().put("Provider", "BytePlus").put("ProviderParams", params)
    }

    @Throws(Exception::class)
    fun validateCustomLlmUrl(value: String?) {
        val url = URI(value!!.trim({ it <= ' ' }))
        if (
            (!"https".equals(url.getScheme(), ignoreCase = true) ||
                url.getHost() == null ||
                url.getUserInfo() != null ||
                url.getFragment() != null)
        ) {
            Log.e(TAG, "[VoiceChatDemo] Custom LLM requires a valid HTTPS endpoint URL.")
            throw IllegalArgumentException("Custom LLM 需要有效的 HTTPS Endpoint URL")
        }
    }

    @Throws(Exception::class)
    private fun tts(settings: AppSettings): JSONObject? {
        val group = settings.ttsProvider
        val language = settings.ttsLanguage()
        if (TtsVoices.MINIMAX == group || TtsVoices.ELEVENLABS == group) {
            val params =
                JSONObject()
                    .put("VoiceID", TtsVoices.id(group, settings.character, settings.voiceType))
            if (TtsVoices.MINIMAX == group) {
                params
                    .put("Model", "speech-2.8-turbo")
                    .put("Language", TtsVoices.minimaxLanguage(settings.character))
            } else {
                params.put("ModelID", "eleven_flash_v2_5")
                if (AppSettings.isOtherLanguage(settings.character)) {
                    params.put("Language", AppSettings.languageFor(settings.character).substringBefore("-"))
                }
            }
            return JSONObject()
                .put("Provider", if (TtsVoices.MINIMAX == group) "minimax_bidirection" else "Elevenlabs")
                .put("ProviderParams", params)
        }
        if (TtsVoices.GATEWAY == group) {
            val params =
                gatewayParams(
                    settings.gatewayUrl,
                    settings.gatewayKey,
                    settings.gatewayExtraData,
                    settings.gatewayExtraHeader,
                )
            if (settings.gatewayVoice.trim({ it <= ' ' }).isEmpty()) {
                Log.e(TAG, "[VoiceChatDemo] AI Gateway requires a voice.")
                throw IllegalArgumentException("AI Gateway 需要 Voice")
            }
            params!!.put("Voice", settings.gatewayVoice.trim({ it <= ' ' }))
            putGatewayNumber(params, "OutputAudioPitchRate", settings.gatewayPitch)
            putGatewayNumber(params, "OutputAudioSpeedRate", settings.gatewaySpeed)
            putGatewayNumber(params, "OutputAudioVolume", settings.gatewayVolume)
            return JSONObject().put("Provider", "ai_gateway").put("ProviderParams", params)
        }
        if (TtsVoices.GOOGLE == group) {
            val voice = TtsVoices.id(group, settings.character, settings.voiceType)
            return JSONObject()
                .put("Provider", "Google")
                .put(
                    "ProviderParams",
                    JSONObject()
                        .put(
                            "VoiceSelection",
                            JSONObject()
                                .put(
                                    "LanguageCode",
                                    voice!!.substring(0, voice!!.indexOf("-Chirp3-HD-")),
                                )
                                .put("Name", voice),
                        )
                        .put(
                            "StreamingAudioConfig",
                            JSONObject().put("SampleRateHertz", 24000).put("SpeakingRate", 1.0),
                        ),
                )
                .put("IgnoreBracketText", JSONArray().put(1).put(2))
        }
        if (TtsVoices.OPENAI == group) {
            return JSONObject()
                .put("Provider", "openai")
                .put(
                    "ProviderParams",
                    JSONObject()
                        .put("Model", "tts-1")
                        .put("Voice", TtsVoices.id(group, settings.character, settings.voiceType))
                        .put("Language", language)
                        .put("Region", "us-west-2")
                        .put("Speed", "1.0"),
                )
        }
        if (TtsVoices.AMAZON == group) {
            return JSONObject()
                .put("Provider", "amazon")
                .put(
                    "ProviderParams",
                    JSONObject()
                        .put("VoiceID", TtsVoices.id(group, settings.character, settings.voiceType))
                        .put("Region", "us-west-2")
                        .put("Language", language),
                )
        }
        if ((TtsVoices.SEED_1 == group || TtsVoices.SEED_2 == group || TtsVoices.CUSTOM == group)) {
            val voiceId =
                if (TtsVoices.CUSTOM == group) settings.customVoiceId.trim({ it <= ' ' })
                else TtsVoices.id(group, settings.character, settings.voiceType)
            if (voiceId!!.isEmpty()) {
                Log.e(TAG, "[VoiceChatDemo] Enter a custom TTS voice ID.")
                throw IllegalArgumentException("请输入自定义 TTS Voice ID")
            }
            val seed2 =
                (TtsVoices.SEED_2 == group ||
                    TtsVoices.CUSTOM == group && "2.0" == settings.customSeedVersion)
            return JSONObject()
                .put("Provider", "byteplus_Bidirectional_streaming")
                .put(
                    "ProviderParams",
                    JSONObject()
                        .put("app", JSONObject())
                        .put("audio", JSONObject().put("voice_type", voiceId))
                        .put(
                            "resourceId",
                            if (seed2) "seed-tts-2.0" else "volc.service_type.1000009",
                        ),
                )
        }
        Log.e(TAG, "[VoiceChatDemo] Unsupported TTS provider.")
        throw IllegalArgumentException("不支持的 TTS 提供方")
    }

    @Throws(Exception::class)
    private fun gatewayParams(
        urlValue: String?,
        key: String?,
        extraData: String?,
        extraHeader: String?,
    ): JSONObject? {
        val url = URI(urlValue!!.trim({ it <= ' ' }))
        if (
            (!("ws" == url.getScheme() || "wss" == url.getScheme()) ||
                url.getHost() == null ||
                url.getUserInfo() != null ||
                url.getFragment() != null ||
                key!!.trim({ it <= ' ' }).isEmpty())
        ) {
            Log.e(TAG, "[VoiceChatDemo] AI Gateway requires a valid WebSocket URL and API key.")
            throw IllegalArgumentException("AI Gateway 需要有效的 WebSocket URL 和 API Key")
        }
        return JSONObject()
            .put("URL", urlValue!!.trim({ it <= ' ' }))
            .put("APIKey", key!!.trim({ it <= ' ' }))
            .put("ExtraData", gatewayObject(extraData, false))
            .put("ExtraHeader", gatewayObject(extraHeader, true))
    }

    @Throws(Exception::class)
    fun gatewayObject(text: String?, headers: Boolean): JSONObject? {
        val `object` =
            if (text!!.trim({ it <= ' ' }).isEmpty()) JSONObject()
            else JSONObject(text!!.trim({ it <= ' ' }))
        if (headers) {
            val names = `object`.keys()
            while (names!!.hasNext()) {
                val name = names!!.next()
                val value = `object`.get(name)
                if (
                    (!HEADER_NAME.matcher(name)!!.matches() ||
                        !(value is String) ||
                        (value as String).contains("\r") ||
                        (value as String).contains("\n"))
                ) {
                    Log.e(TAG, "[VoiceChatDemo] ExtraHeader requires valid header names and single-line string values.")
                    throw IllegalArgumentException("ExtraHeader 需要合法的 Header 名和单行字符串值")
                }
            }
        }
        return `object`
    }

    @Throws(Exception::class)
    private fun putGatewayNumber(params: JSONObject?, field: String?, value: String?) {
        if (value!!.trim({ it <= ' ' }).isEmpty()) return
        val number = java.lang.Double.parseDouble(value!!.trim({ it <= ' ' }))
        if (!java.lang.Double.isFinite(number)) {
            Log.e(TAG, "[VoiceChatDemo] $field must be a finite number.")
            throw IllegalArgumentException(field!! + " 必须是有限数字")
        }
        params!!.put(field, number)
    }

    @Throws(Exception::class)
    fun stop(session: JSONObject?, realtime: Boolean) {
        proxyAction("stop", realtime, base(session))
    }

    @Throws(Exception::class)
    private fun avatar(settings: AppSettings): JSONObject? {
        val avatarId: String?
        if ("Alinna · realistic" == settings.avatarRole) {
            avatarId = "dvp_Alinna_realisticbg_20241224"
        } else if ("Alinna · studio" == settings.avatarRole) {
            avatarId = "dvp_Alinna_emotionsit_agora"
        } else if ("My AI Avatar" == settings.avatarRole) {
            avatarId = if (settings.avatarId == null) "" else settings.avatarId.trim({ it <= ' ' })
            if (avatarId!!.isEmpty()) {
                Log.e(TAG, "[VoiceChatDemo] Enter a digital avatar ID.")
                throw IllegalArgumentException("请输入 Digital Avatar ID")
            }
        } else {
            Log.e(TAG, "[VoiceChatDemo] Unsupported avatar role.")
            throw IllegalArgumentException("不支持的数字人角色")
        }
        return JSONObject()
            .put("Enabled", true)
            .put("Provider", "Akool")
            .put("AvatarUserID", avatarId)
            .put("ProviderParams", JSONObject().put("ApiKey", "").put("AvatarId", avatarId))
    }

    fun selectedAvatar(settings: AppSettings): Boolean {
        return (settings.avatarRole != null &&
            "None" != settings.avatarRole &&
            "Please select a vendor" != settings.avatarRole)
    }

    fun subtitleMode(settings: AppSettings): Int {
        val supportsDelta =
            (selectedAvatar(settings) ||
                (TtsVoices.SEED_1 != settings.ttsProvider &&
                    !(TtsVoices.CUSTOM == settings.ttsProvider &&
                        "1.0" == settings.customSeedVersion)))
        return if (supportsDelta) 1 else 0
    }

    private fun phrase(value: String?, fallback: String?): String? {
        if (value == null || value!!.trim({ it <= ' ' }).isEmpty()) return fallback
        return value!!
            .trim({ it <= ' ' })
            .substring(0, Math.min(2000, value!!.trim({ it <= ' ' }).length))
    }

    @Throws(Exception::class)
    private fun base(session: JSONObject?): JSONObject? {
        return JSONObject()
            .put("AppId", session!!.getString("appId"))
            .put("RoomId", session!!.getString("roomId"))
            .put("TaskId", session!!.getString("taskId"))
    }

    @Throws(Exception::class)
    private fun proxyAction(action: String?, realtime: Boolean, body: JSONObject?) {
        body!!.put("CallType", if (realtime) "realtime" else "voicechat")
        if (BuildConfig.DEBUG && "start" == action) {
            val logBody = JSONObject(body!!.toString())
            SessionBackend.redactSecrets(logBody)
            val config = logBody.toString()
            val chunkSize = 900
            var start = 0
            var part = 1
            while (start < config!!.length) {
                var end = Math.min(start + chunkSize, config!!.length)
                if (end < config!!.length && Character.isHighSurrogate(config!![end - 1])) end--
                Log.d(
                    TAG,
                    ("[VoiceChatDemo] proxy start config (part " + part + "): " + config!!.substring(start, end)),
                )
                start = end
                part++
            }
        }
        val response =
            SessionBackend.request(
                "POST",
                ("aigcProxy?Env=online" +
                    (if (realtime) "&RtcEnv=test&CallType=realtime" else "") +
                    "&Brief=" +
                    action +
                    "&Version=2025-05-01"),
                body,
                realtime,
            )
        if ("ok" != response!!.optString("Result")) {
            Log.e(TAG, "[VoiceChatDemo] Agent action failed: the proxy response was not ok. action=$action realtime=$realtime")
            throw IllegalStateException("proxy " + action + " 未返回 ok")
        }
    }

}
