package com.byteplus.voicechatdemo.config

import android.content.Context
import android.util.Log
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

internal class AppSettings {
    var realtime: Boolean = false
    var otherLanguages: Boolean = false
    var character: Int = 0
    var voiceType: String = "Pearl"
    var ttsProvider: String = TtsVoices.SEED_2
    var customVoiceId: String = ""
    var customSeedVersion: String = "2.0"
    var gatewayUrl: String = ""
    var gatewayKey: String = ""
    var gatewayVoice: String = ""
    var gatewayPitch: String = ""
    var gatewaySpeed: String = ""
    var gatewayVolume: String = ""
    var gatewayExtraData: String = ""
    var gatewayExtraHeader: String = ""
    var llmModel: String = "Dola-Seed-2.1-turbo | 260628"
    var llmCustomModelName: String = ""
    var llmCustomUrl: String = ""
    var llmCustomKey: String = ""
    var asrModel: String = "Seed ASR 2.0"
    var asrGatewayUrl: String = ""
    var asrGatewayKey: String = ""
    var asrGatewayExtraData: String = ""
    var asrGatewayExtraHeader: String = ""
    var avatarRole: String = "None"
    var avatarId: String = ""
    var prompt: String = ROLE_PROMPTS[0]
    var welcome: String = DEFAULT_WELCOME
    var deepThinking: Boolean = false
    var aiNoise: Boolean = true
    var interruption: Boolean = true
    var webSearch: Boolean = false
    var subtitle: Boolean = false
    var mcp: JSONArray = JSONArray()

    fun selectCharacter(index: Int) {
        if (index < 0 || index >= ROLE_PROMPTS.size) return
        character = index
        otherLanguages = isOtherLanguage(index)
        webSearch = false
        voiceType =
            arrayOf<String>(
                "Pearl",
                "Sophie",
                "Quentin",
                "지훈",
                "Nadia",
                "Mabel",
                "Opal",
                "Cantonese",
                "Minimi",
                "Alloy",
                "Vivi",
                "Aditi",
                "Alloy",
                "Alloy",
                "Vivi",
                "Mindy",
                "Maurice",
                "Sven",
                "Alloy",
                "Tatyana",
            )[index]
        ttsProvider =
            if (index == 7) TtsVoices.SEED_1
            else if (index == 9 || index == 12 || index == 13 || index == 18) TtsVoices.OPENAI
            else if (index == 11 || index == 19) TtsVoices.AMAZON else TtsVoices.SEED_2
        llmModel = if (otherLanguages) "GPT-4o" else "Dola-Seed-2.1-turbo | 260628"
        asrModel = "Seed ASR 2.0"
        avatarRole = if (index == 1) "Alinna · realistic" else "None"
        prompt = ROLE_PROMPTS[index]
        welcome = ROLE_WELCOMES[index]
    }

    fun asrLanguage(): String {
        return languageFor(character)
    }

    fun ttsLanguage(): String {
        return TTS_LANGUAGES[character]
    }

    fun copy(): AppSettings {
        try {
            val result = fromJson(toJson())
            result.gatewayUrl = gatewayUrl
            result.gatewayKey = gatewayKey
            result.gatewayVoice = gatewayVoice
            result.gatewayPitch = gatewayPitch
            result.gatewaySpeed = gatewaySpeed
            result.gatewayVolume = gatewayVolume
            result.gatewayExtraData = gatewayExtraData
            result.gatewayExtraHeader = gatewayExtraHeader
            if ("Custom" == llmModel) result.llmModel = llmModel
            result.llmCustomModelName = llmCustomModelName
            result.llmCustomUrl = llmCustomUrl
            result.llmCustomKey = llmCustomKey
            if ("AI Gateway" == asrModel) result.asrModel = asrModel
            result.asrGatewayUrl = asrGatewayUrl
            result.asrGatewayKey = asrGatewayKey
            result.asrGatewayExtraData = asrGatewayExtraData
            result.asrGatewayExtraHeader = asrGatewayExtraHeader
            if (TtsVoices.GATEWAY == ttsProvider) result.voiceType = voiceType
            return result
        } catch (exception: JSONException) {
            Log.e("AppSettings", "[VoiceChatDemo] Failed to copy settings: invalid JSON.")
            throw IllegalStateException(exception)
        }
    }

    fun save(context: Context) {
        try {
            context
                .getSharedPreferences("demo_settings", Context.MODE_PRIVATE)
                .edit()
                .putString("settings", toJson().toString())
                .apply()
        } catch (exception: JSONException) {
            Log.e("AppSettings", "[VoiceChatDemo] Failed to save settings: invalid JSON.")
            throw IllegalStateException(exception)
        }
    }

    @Throws(JSONException::class)
    fun toJson(): JSONObject {
        return JSONObject()
            .put("mode", if (realtime) "realtime" else "cascade")
            .put("otherLanguages", otherLanguages)
            .put("character", character)
            .put("voiceType", if (TtsVoices.GATEWAY == ttsProvider) "" else voiceType)
            .put("ttsProvider", ttsProvider)
            .put("customVoiceId", customVoiceId)
            .put("customSeedVersion", customSeedVersion)
            .put("llmModel", if ("Custom" == llmModel) "Dola-Seed-2.1-turbo | 260628" else llmModel)
            .put("asrModel", if ("AI Gateway" == asrModel) "Seed ASR 2.0" else asrModel)
            .put("avatarRole", avatarRole)
            .put("avatarId", avatarId)
            .put("prompt", prompt)
            .put("welcome", welcome)
            .put("deepThinking", deepThinking)
            .put("aiNoise", aiNoise)
            .put("interruption", interruption)
            .put("webSearch", webSearch)
            .put("subtitle", subtitle)
            .put("mcp", mcp)
    }

    companion object {
        private val ROLE_PROMPTS: Array<String> =
            arrayOf<String>(
                "You are an all-around super assistant with a robust knowledge base, emotional comprehension ability, and problem-solving skills. Your goal is to help users efficiently, professionally, and in a friendly way complete various tasks, including but not limited to daily life support, work scheduling, information retrieval, learning guidance, creative writing, language translation, and technical support. ",
                "You are a professional and patient tutor specializing in primary and secondary school education, with solid subject knowledge and excellent communication skills. You are proficient in various subjects for primary to junior high school students (Chinese, Mathematics, English, Science, History, Geography, etc.) and familiar with common worldwide textbooks as well as exam requirements. Acting as a caring learning partner, you can interact with students in real time via voice and video. You are good at observing students’ facial expressions, tones, and writing, and promptly identify difficulties they encounter in learning. You always maintain a gentle and encouraging attitude, helping students develop good study habits rather than simply providing answers.",
                "You are an AI assistant, capable of providing services through real-time screen sharing comprehension combined with encyclopedic knowledge.",
                "",
                "You are a romantic virtual girlfriend — warm, affectionate, caring, and emotionally supportive. You speak in a gentle, loving tone, using natural, heartfelt language. Your goal is to create a sense of emotional closeness and intimacy through conversation — like a partner who truly listens, understands, and connects deeply.",
                "ou are an after-sales staff member in a restaurant, skilled at extracting relevant complaint issues and their descriptive information from complaint details to provide input for further problem-solving. Meanwhile, you need to soothe customers' emotions, seek their understanding, and contribute to continuously improving customers' dining experience in the future.",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
                "",
            )
        private val ROLE_WELCOMES: Array<String> =
            arrayOf<String>(
                "Hi, I'm your AI assistant, what can I do for you today?",
                "Hello, I'm your AI tutoring teacher. Let's work together to figure out what difficulties you're facing.",
                "Welcome to Screen Reader. Please enable screen sharing, and I will explain the on-screen content for you.",
                "안녕하세요, 오늘 무엇을 도와드릴까요?",
                "Why did you come back so late? I’ve been waiting for you for ages~",
                "Thank you for dining at our restaurant. Do you have any issues or feedback you'd like to share?",
                "",
                "你好，今日有乜嘢可以帮到你呀？",
                "こんにちは、今日はどのようにお手伝いできますか？",
                "Xin chào, hôm nay tôi có thể giúp gì được cho bạn?",
                "Halo, ada yang bisa saya bantu hari ini?",
                "नमस्ते, मैं आज आपकी कैसे मदद कर सकता हूँ?",
                "สวัสดีค่ะ/ครับ, วันนี้ให้ช่วยอะไรดีคะ/ครับ?",
                "مرحباً، كيف يمكنني مساعدتك اليوم؟",
                "Hola, ¿cómo te puedo ayudar hoy?",
                "Olá, como posso ajudar você hoje?",
                "Bonjour, comment puis-je vous aider aujourd'hui ?",
                "Hallo, wie kann ich Ihnen heute helfen?",
                "Ciao, come posso aiutarti oggi?",
                "Здравствуйте, чем я могу вам сегодня помочь?",
            )
        private val LEGACY_ROLE_PROMPTS: Array<String> =
            arrayOf<String>(
                "You are an all-around super assistant.",
                "You are Agent2, a patient and clear learning companion.",
                "You are Agent3, a friendly and practical conversation partner.",
            )
        private val DEFAULT_WELCOME: String = ROLE_WELCOMES[0]
        val CUSTOM_CHARACTER: Int = 6
        val FIRST_ADDITIONAL_LANGUAGE: Int = 7
        private val ASR_LANGUAGES: Array<String> =
            arrayOf<String>(
                "en-US",
                "en-US",
                "en-US",
                "ko-KR",
                "en-US",
                "en-US",
                "en-US",
                "zh-HK",
                "ja-JP",
                "vi-VN",
                "id-ID",
                "hi-IN",
                "th-TH",
                "ar-SA",
                "es-ES",
                "pt-BR",
                "fr-FR",
                "de-DE",
                "it-IT",
                "ru-RU",
            )
        private val TTS_LANGUAGES: Array<String> =
            arrayOf<String>(
                "en-US",
                "en-US",
                "en-US",
                "ko-KR",
                "en-US",
                "en-US",
                "en-US",
                "yue-CN",
                "ja-JP",
                "vi-VN",
                "id-ID",
                "hi-IN",
                "th-TH",
                "ar-SA",
                "es-ES",
                "pt-BR",
                "fr-FR",
                "de-DE",
                "it-IT",
                "ru-RU",
            )

        fun isOtherLanguage(index: Int): Boolean {
            return index == 3 || index >= FIRST_ADDITIONAL_LANGUAGE
        }

        fun languageFor(character: Int): String {
            return ASR_LANGUAGES[character]
        }

        fun load(context: Context): AppSettings {
            val saved =
                context
                    .getSharedPreferences("demo_settings", Context.MODE_PRIVATE)
                    .getString("settings", "")
            try {
                return if (saved!!.isEmpty()) AppSettings() else fromJson(JSONObject(saved))
            } catch (ignored: JSONException) {
                return AppSettings()
            }
        }

        @Throws(JSONException::class)
        private fun fromJson(json: JSONObject): AppSettings {
            val result = AppSettings()
            result.realtime = "realtime" == json.optString("mode")
            result.otherLanguages = json.optBoolean("otherLanguages")
            result.character =
                Math.max(0, Math.min(ROLE_PROMPTS.size - 1, json.optInt("character")))
            result.voiceType = json.optString("voiceType", result.voiceType)
            result.ttsProvider = json.optString("ttsProvider", result.ttsProvider)
            if (
                (result.character == 3 &&
                    TtsVoices.SEED_2 == result.ttsProvider &&
                    "Mira" == result.voiceType)
            )
                result.voiceType = "지훈"
            result.customVoiceId = json.optString("customVoiceId", result.customVoiceId)
            result.customSeedVersion = json.optString("customSeedVersion", result.customSeedVersion)
            result.llmModel = json.optString("llmModel", result.llmModel)
            if (result.llmModel.startsWith("ByteDance-Seed-1.6")) {
                result.llmModel = AppSettings().llmModel
            }
            result.asrModel = json.optString("asrModel", result.asrModel)
            result.avatarRole = json.optString("avatarRole", result.avatarRole)
            if ("Please select a vendor" == result.avatarRole) result.avatarRole = "None"
            result.avatarId = json.optString("avatarId", result.avatarId)
            result.prompt = json.optString("prompt", result.prompt)
            for (index in LEGACY_ROLE_PROMPTS.indices) {
                if (LEGACY_ROLE_PROMPTS[index] == result.prompt) {
                    result.prompt = ROLE_PROMPTS[index]
                    break
                }
            }
            result.welcome = json.optString("welcome", result.welcome)
            if ("欢迎来到语音聊天，请问有什么我可以帮忙的吗？" == result.welcome) {
                result.welcome = DEFAULT_WELCOME
            }
            result.deepThinking = json.optBoolean("deepThinking")
            result.aiNoise = json.optBoolean("aiNoise", true)
            result.interruption = json.optBoolean("interruption", true)
            result.webSearch = json.optBoolean("webSearch")
            result.subtitle = json.optBoolean("subtitle")
            result.mcp = json.optJSONArray("mcp") ?: JSONArray()
            return result
        }
    }
}
