package com.byteplus.voicechatdemo.config

import android.util.Log

internal object TtsVoices {
    val SEED_2: String = "Seed TTS 2.0"
    val SEED_1: String = "Seed TTS 1.0"
    val OPENAI: String = "OpenAI"
    val AMAZON: String = "Amazon"
    val GOOGLE: String = "Google"
    val CUSTOM: String = "Custom"
    val GATEWAY: String = "AI Gateway"
    val MINIMAX: String = "MiniMax"
    val ELEVENLABS: String = "ElevenLabs"

    // Name, voice_type, description. Keep the IDs and scene filters in sync with the Web Demo.
    private val SEED_2_COMMON: Array<Array<String>> =
        arrayOf<Array<String>>(
            arrayOf<String>(
                "Vivi",
                "zh_female_vv_uranus_bigtts",
                "English, Chinese, Spanish, Indonesian",
            ),
            arrayOf<String>(
                "Mindy",
                "zh_female_xiaohe_uranus_bigtts",
                "English, Chinese, Spanish, Indonesian, Portuguese",
            ),
            arrayOf<String>("Stokie", "en_female_stokie_uranus_bigtts", "English, General Scene"),
            arrayOf<String>("Dacey", "en_female_dacey_uranus_bigtts", "English, Sweet"),
            arrayOf<String>("Tim", "en_male_tim_uranus_bigtts", "English, Clear"),
            arrayOf<String>("Kian", "zh_male_m191_uranus_bigtts", "English, Chinese, Clear"),
            arrayOf<String>("Cedric", "zh_male_taocheng_uranus_bigtts", "English, Chinese, Clear"),
            arrayOf<String>("Sophie", "zh_male_sophie_uranus_bigtts", "English, Chinese, Clear"),
            arrayOf<String>(
                "Jean",
                "zh_female_yingyujiaoxue_uranus_bigtts",
                "English, Chinese, Warm",
            ),
            arrayOf<String>("Magnus", "zh_male_dayi_uranus_bigtts", "English, Chinese, Clear"),
            arrayOf<String>("Mabel", "zh_female_mizai_uranus_bigtts", "English, Chinese, Sweet"),
            arrayOf<String>("Nadia", "zh_female_jitangnv_uranus_bigtts", "English, Chinese, Warm"),
            arrayOf<String>(
                "Opal",
                "zh_female_meilinvyou_uranus_bigtts",
                "English, Chinese, Charming",
            ),
            arrayOf<String>(
                "Pearl",
                "zh_female_liuchangnv_uranus_bigtts",
                "English, Chinese, Clear",
            ),
            arrayOf<String>(
                "Quentin",
                "zh_male_ruyayichen_uranus_bigtts",
                "English, Chinese, Warm",
            ),
            arrayOf<String>("Vienna", "zh_female_vivo_uranus_bigtts", "English, Chinese, Clear"),
            arrayOf<String>("Alina", "zh_female_xiaoai_uranus_bigtts", "English, Chinese, Clear"),
            arrayOf<String>("Corinne", "zh_female_cancan_uranus_bigtts", "English, Chinese, Vivid"),
            arrayOf<String>(
                "Esther",
                "zh_female_tianmeixiaoyuan_uranus_bigtts",
                "English, Chinese, Sweet",
            ),
            arrayOf<String>(
                "Freya",
                "zh_female_tianmeitaozi_uranus_bigtts",
                "English, Chinese, Sweet",
            ),
            arrayOf<String>(
                "Gigi",
                "zh_female_shuangkuaisisi_uranus_bigtts",
                "English, Chinese, Vivid",
            ),
            arrayOf<String>("Holly", "zh_female_peiqi_uranus_bigtts", "English, Chinese, Cute"),
            arrayOf<String>("Lyla", "zh_female_xiaoxue_uranus_bigtts", "English, Chinese, Warm"),
            arrayOf<String>("Daisy", "zh_female_yuanqi_uranus_bigtts", "English, Chinese, Vivid"),
            arrayOf<String>(
                "Tracy",
                "zh_female_kefunvsheng_uranus_bigtts",
                "Spanish, Chinese, Warm",
            ),
            arrayOf<String>(
                "Jess",
                "zh_male_shaonianzixin_uranus_bigtts",
                "Spanish, Indonesian, Portuguese, English, Chinese",
            ),
            arrayOf<String>(
                "Pinky",
                "zh_female_linjianvhai_uranus_bigtts",
                "Spanish, English, Chinese, Sweet",
            ),
            arrayOf<String>(
                "Sandy",
                "zh_female_sajiaoxuemei_uranus_bigtts",
                "Spanish, English, Chinese, Sweet",
            ),
            arrayOf<String>("Felix", "zh_male_liufei_uranus_bigtts", "Chinese, Clear"),
            arrayOf<String>("Celeste", "zh_female_qingxinnvsheng_uranus_bigtts", "Chinese, Clear"),
            arrayOf<String>("Monkey King", "zh_male_sunwukong_uranus_bigtts", "Chinese, Clear"),
            arrayOf<String>("Minimi", "jp_female_minimi_uranus_bigtts", "Japanese, Clear"),
            arrayOf<String>("지훈", "kr_male_shane_uranus_bigtts", "Korean, Clear"),
            arrayOf<String>("Han", "id_male_han_uranus_bigtts", "Indonesian, Clear"),
            arrayOf<String>("Felipe", "es_male_felipe_uranus_bigtts", "Spanish, Clear"),
            arrayOf<String>("Maurice", "fr_male_fr_m29_uranus_bigtts", "French, Clear"),
            arrayOf<String>("Sven", "de_male_seven_uranus_bigtts", "German, Clear"),
        )
    private val SEED_2_HELPER_ONLY_NAMES: Set<String> =
        setOf("Minimi", "지훈", "Han", "Felipe", "Maurice", "Sven")
    private val SEED_1_COMMON: Array<Array<String>> =
        arrayOf<Array<String>>(
            arrayOf<String>(
                "Luna",
                "zh_female_cancan_mars_bigtts",
                "English & Chinese, General Scene",
            ),
            arrayOf<String>(
                "Edward",
                "zh_male_baqiqingshu_mars_bigtts",
                "Chinese, Audio Book Scene",
            ),
            arrayOf<String>(
                "Emma",
                "zh_female_wenroushunv_mars_bigtts",
                "Chinese, Audio Book Scene",
            ),
            arrayOf<String>("Anna", "en_female_anna_mars_bigtts", "English, General Scene"),
            arrayOf<String>(
                "Olivia",
                "zh_female_qingxinnvsheng_mars_bigtts",
                "English & Chinese, General Scene",
            ),
            arrayOf<String>(
                "Lily",
                "zh_female_linjia_mars_bigtts",
                "English & Chinese, General Scene",
            ),
            arrayOf<String>(
                "Tina",
                "zh_female_shaoergushi_mars_bigtts",
                "English & Chinese, Dubbing Scene",
            ),
            arrayOf<String>(
                "William",
                "zh_male_silang_mars_bigtts",
                "English & Chinese, Dubbing Scene",
            ),
            arrayOf<String>(
                "James",
                "zh_male_jieshuonansheng_mars_bigtts",
                "English & Chinese, Dubbing Scene",
            ),
            arrayOf<String>(
                "Grace",
                "zh_female_jitangmeimei_mars_bigtts",
                "English & Chinese, Dubbing Scene",
            ),
            arrayOf<String>(
                "Sophia",
                "zh_female_tiexinnvsheng_mars_bigtts",
                "English & Chinese, Dubbing Scene",
            ),
            arrayOf<String>(
                "Mia",
                "zh_female_qiaopinvsheng_mars_bigtts",
                "English & Chinese, Dubbing Scene",
            ),
            arrayOf<String>(
                "Ava",
                "zh_female_mengyatou_mars_bigtts",
                "English & Chinese, Dubbing Scene",
            ),
            arrayOf<String>("Adam", "en_male_adam_mars_bigtts", "American English, General Scene"),
            arrayOf<String>(
                "Sarah",
                "en_female_sarah_mars_bigtts",
                "American English, General Scene",
            ),
            arrayOf<String>("Dryw", "en_male_dryw_mars_bigtts", "American English, General Scene"),
            arrayOf<String>("Smith", "en_male_smith_mars_bigtts", "British English, General Scene"),
            arrayOf<String>(
                "Isabella",
                "zh_female_wanwanxiaohe_moon_bigtts",
                "Chinese, Taiwanese Accent",
            ),
            arrayOf<String>(
                "Andrew",
                "zh_male_guozhoudege_moon_bigtts",
                "Chinese, Cantonese Accent",
            ),
            arrayOf<String>(
                "Charlotte",
                "zh_female_gaolengyujie_moon_bigtts",
                "Chinese, Role Scene",
            ),
            arrayOf<String>(
                "Robert",
                "zh_female_wanqudashu_moon_bigtts",
                "Chinese, Cantonese Accent",
            ),
            arrayOf<String>(
                "Thomas",
                "zh_male_jingqiangkanye_moon_bigtts",
                "Chinese, Beijing Accent",
            ),
            arrayOf<String>(
                "Mark",
                "zh_male_wennuanahu_moon_bigtts",
                "English & Chinese, General Scene",
            ),
            arrayOf<String>("Lila", "zh_female_linjianvhai_moon_bigtts", "Chinese, General Scene"),
            arrayOf<String>(
                "Ethan",
                "zh_male_shaonianzixin_moon_bigtts",
                "English & Chinese, General Scene",
            ),
            arrayOf<String>(
                "Joseph",
                "zh_male_yuanboxiaoshu_moon_bigtts",
                "Chinese, General Scene",
            ),
            arrayOf<String>(
                "Elena",
                "zh_female_daimengchuanmei_moon_bigtts",
                "Chinese, Sichuan Accent",
            ),
            arrayOf<String>(
                "George",
                "zh_male_yangguangqingnian_moon_bigtts",
                "Chinese, General Scene",
            ),
            arrayOf<String>(
                "Aria",
                "zh_female_shuangkuaisisi_moon_bigtts",
                "English & Chinese, General Scene",
            ),
            arrayOf<String>(
                "Glen",
                "en_male_glen_emo_v2_mars_bigtts",
                "American English, Emotion Scene",
            ),
            arrayOf<String>(
                "Sylus",
                "en_male_sylus_emo_v2_mars_bigtts",
                "American English, Emotion Scene",
            ),
            arrayOf<String>(
                "Candice",
                "en_female_candice_emo_v2_mars_bigtts",
                "American English, Emotion Scene",
            ),
            arrayOf<String>(
                "Lauren",
                "en_female_lauren_moon_bigtts",
                "American English, General Scene",
            ),
            arrayOf<String>(
                "Darcie",
                "en_female_product_darcie_moon_bigtts",
                "American English, General Scene",
            ),
            arrayOf<String>(
                "Nara",
                "en_female_nara_moon_bigtts",
                "American English, General Scene",
            ),
            arrayOf<String>(
                "Sophie",
                "zh_female_sophie_conversation_wvae_bigtts",
                "American English, General Scene",
            ),
            arrayOf<String>(
                "Dacey",
                "en_female_dacey_conversation_wvae_bigtts",
                "American English, General Scene",
            ),
            arrayOf<String>(
                "Owen",
                "en_male_charlie_conversation_wvae_bigtts",
                "American English, General Scene",
            ),
            arrayOf<String>(
                "Luna New",
                "en_female_sarah_new_conversation_wvae_bigtts",
                "American English, General Scene",
            ),
            arrayOf<String>(
                "Delicate Girl",
                "en_female_daisy_moon_bigtts",
                "British English, General Scene",
            ),
            arrayOf<String>("Cantonese", "zh_female_yueyunv_mars_bigtts", "Cantonese"),
            arrayOf<String>("さとみ", "multi_female_sophie_conversation_wvae_bigtts", "Japanese"),
            arrayOf<String>("まさお", "multi_male_xudong_conversation_wvae_bigtts", "Japanese"),
            arrayOf<String>("つき", "multi_female_maomao_conversation_wvae_bigtts", "Japanese"),
            arrayOf<String>("あけみ", "multi_female_gaolengyujie_moon_bigtts", "Japanese"),
            arrayOf<String>("ひかる", "multi_zh_male_youyoujunzi_moon_bigtts", "Japanese"),
            arrayOf<String>("かずね", "multi_male_jingqiangkanye_moon_bigtts", "Spanish"),
            arrayOf<String>("はるこ", "multi_female_shuangkuaisisi_moon_bigtts", "Spanish"),
            arrayOf<String>("ひろし", "multi_male_wanqudashu_moon_bigtts", "Spanish"),
            arrayOf<String>("Lucia", "multi_male_M100_conversation_wvae_bigtts", "Spanish"),
        )
    private val SEED_1_HELPER_ONLY_NAMES: Set<String> =
        setOf(
            "Cantonese",
            "さとみ",
            "まさお",
            "つき",
            "あけみ",
            "ひかる",
            "かずね",
            "はるこ",
            "ひろし",
            "Lucia",
        )
    private val OPENAI_VOICES: Array<Array<String>> =
        arrayOf<Array<String>>(
            arrayOf<String>("Alloy", "alloy", ""),
            arrayOf<String>("Echo", "echo", ""),
            arrayOf<String>("Fable", "fable", ""),
            arrayOf<String>("Onyx", "onyx", ""),
            arrayOf<String>("Nova", "nova", ""),
            arrayOf<String>("Shimmer", "shimmer", ""),
        )
    private val AMAZON_VOICES: Array<Array<String>> =
        arrayOf<Array<String>>(
            arrayOf<String>("Matthew", "Matthew", ""),
            arrayOf<String>("Mizuki", "Mizuki", ""),
            arrayOf<String>("Takumi", "Takumi", ""),
            arrayOf<String>("Seoyeon", "Seoyeon", ""),
            arrayOf<String>("Aditi", "Aditi", ""),
            arrayOf<String>("Filiz", "Filiz", ""),
            arrayOf<String>("Conchita", "Conchita", ""),
            arrayOf<String>("Lucia", "Lucia", ""),
            arrayOf<String>("Enrique", "Enrique", ""),
            arrayOf<String>("Camila", "Camila", ""),
            arrayOf<String>("Vitoria", "Vitoria", ""),
            arrayOf<String>("Ricardo", "Ricardo", ""),
            arrayOf<String>("Celine", "Celine", ""),
            arrayOf<String>("Léa", "Lea", ""),
            arrayOf<String>("Mathieu", "Mathieu", ""),
            arrayOf<String>("Marlene", "Marlene", ""),
            arrayOf<String>("Vicki", "Vicki", ""),
            arrayOf<String>("Hans", "Hans", ""),
            arrayOf<String>("Carla", "Carla", ""),
            arrayOf<String>("Bianca", "Bianca", ""),
            arrayOf<String>("Giorgio", "Giorgio", ""),
            arrayOf<String>("Tatyana", "Tatyana", ""),
            arrayOf<String>("Maxim", "Maxim", ""),
        )
    private val GOOGLE_NAMES: Array<String> =
        arrayOf<String>(
            "Achernar",
            "Achird",
            "Algenib",
            "Algieba",
            "Alnilam",
            "Aoede",
            "Autonoe",
            "Callirrhoe",
            "Charon",
            "Despina",
            "Enceladus",
            "Erinome",
            "Fenrir",
            "Gacrux",
            "Iapetus",
            "Kore",
            "Laomedeia",
            "Leda",
            "Orus",
            "Pulcherrima",
            "Puck",
            "Rasalgethi",
            "Sadachbia",
            "Sadaltager",
            "Schedar",
            "Sulafat",
            "Umbriel",
            "Vindemiatrix",
            "Zephyr",
            "Zubenelgenubi",
        )

    // Matches feat/bp/ui src/config/voiceChat/ttsPresets.ts, including verbatim voice IDs.
    private val MINIMAX_COMMON: Array<Array<String>> =
        arrayOf(
            arrayOf("Innocent Young Male", "male-qn-qingse", ""),
            arrayOf("Professional Young Male", "male-qn-jingying", ""),
            arrayOf("Dominant Young Male", "male-qn-badao", ""),
            arrayOf("College-Aged Male", "male-qn-daxuesheng", ""),
            arrayOf("Young Girl", "female-shaonv", ""),
            arrayOf("Confident and Sophisticated Female", "female-yujie", ""),
            arrayOf("Mature Female", "female-chengshu", ""),
            arrayOf("Sweet Female", "female-tianmei", ""),
        )
    private val ELEVENLABS_COMMON: Array<Array<String>> =
        arrayOf(
            arrayOf("Amy - Friendly, Young and Natural", "bhJUNIXWQQ94l8eI2VUf", ""),
            arrayOf("Julia - Young, Smooth and Neutral", "tOuLUAIdXShmWH7PEUrU", ""),
            arrayOf("Archer - Conversational", "Fahco4VZzobUeiPqni1S", ""),
            arrayOf("Jerry B - Realistic and Conversational", "1t1EeRixsJrKbiF1zwM6", ""),
        )

    private fun editableVoices(group: String, character: Int): Array<Array<String>> {
        val ids =
            if (group == MINIMAX) {
                when (character) {
                    3 -> arrayOf("Korean_SweetGirl", "Korean_CheerfulBoyfriend", "Korean_EnchantingSister", "Korean_ShyGirl", "Korean_PlayboyCharmer")
                    7 -> arrayOf("Cantonese_ProfessionalHost（F)", "Cantonese_GentleLady", "Cantonese_ProfessionalHost（M)", "Cantonese_PlayfulMan")
                    8 -> arrayOf("Japanese_IntellectualSenior", "Japanese_DecisivePrincess", "Japanese_LoyalKnight", "Japanese_ColdQueen", "Japanese_DependableWoman")
                    9 -> arrayOf("Vietnamese_kindhearted_girl")
                    10 -> arrayOf("Indonesian_SweetGirl", "Indonesian_ReservedYoungMan", "Indonesian_CharmingGirl", "Indonesian_CalmWoman", "Indonesian_DeterminedBoy")
                    11 -> arrayOf("hindi_male_1_v2", "hindi_female_2_v1", "hindi_female_1_v2")
                    12 -> arrayOf("Thai_male_1_sample8", "Thai_male_2_sample2", "Thai_female_1_sample1", "Thai_female_2_sample2")
                    13 -> arrayOf("Arabic_CalmWoman", "Arabic_FriendlyGuy")
                    14 -> arrayOf("Spanish_SereneWoman", "Spanish_MaturePartner", "Spanish_Narrator")
                    15 -> arrayOf("Portuguese_SentimentalLady", "Portuguese_BossyLeader")
                    16 -> arrayOf("French_Male_Speech_New", "French_Female_News Anchor")
                    17 -> arrayOf("German_FriendlyMan", "German_SweetLady")
                    18 -> arrayOf("Italian_BraveHeroine", "Italian_Narrator")
                    19 -> arrayOf("Russian_HandsomeChildhoodFriend", "Russian_BrightHeroine")
                    else -> return MINIMAX_COMMON
                }
            } else {
                when (character) {
                    3 -> arrayOf("8jHHF8rMqMlg8if2mOUe", "4JJwo477JUAx3HV0T7n7")
                    // Web homepage hides Cantonese and Thai until RTC supports their models.
                    7, 12 -> return emptyArray()
                    8 -> arrayOf("0ptCJp0xgdabdcpVtCB5", "pUgmTF2V1ptIKsYb6qON")
                    9 -> arrayOf("aN7cv9yXNrfIR87bDmyD", "foH7s9fX31wFFH2yqrFa")
                    10 -> arrayOf("WXmGNP5rvPWuO0RYTqfP", "TrU3igk19A4aIUi2GAA2")
                    11 -> arrayOf("iWNf11sz1GrUE4ppxTOL", "o6qTxWUeRyzRYZyUNDVJ")
                    13 -> arrayOf("RjFuvnufLX42TYe37ekK", "gVzwmdZzRgBrNjXaTmi5")
                    14 -> arrayOf("htFfPSZGJwjBv1CL0aMD", "86V9x9hrQds83qf7zaGn")
                    15 -> arrayOf("TOXnXBKJSHqTwwqoWW0D", "blPx0tvsvee8CuFd63lX")
                    16 -> arrayOf("93nuHbke4dTER9x2pDwE", "HuLbOdhRlvQQN8oPP0AJ")
                    17 -> arrayOf("gGjaVIGkCSfKUIBYtNT2", "S87WJpstXs0Ge2ukRiXJ")
                    18 -> arrayOf("o4b57JYAECRMJyCEXyIE", "3LTv5xMEHTJYUIMl1jBR")
                    19 -> arrayOf("6YjFofyVXU1ASguf2hTJ", "YBv3qORio413NF5T7j3N")
                    else -> return ELEVENLABS_COMMON
                }
            }
        return ids.map { arrayOf(it, it, "") }.toTypedArray()
    }

    fun minimaxLanguage(character: Int): String =
        when (character) {
            3 -> "Korean"
            7 -> "Chinese,Yue"
            8 -> "Japanese"
            9 -> "Vietnamese"
            10 -> "Indonesian"
            11 -> "Hindi"
            12 -> "Thai"
            13 -> "Arabic"
            14 -> "Spanish"
            15 -> "Portuguese"
            16 -> "French"
            17 -> "German"
            18 -> "Italian"
            19 -> "Russian"
            else -> "auto"
        }

    fun groups(character: Int): Array<String> {
        if (!AppSettings.isOtherLanguage(character)) {
            return arrayOf<String>(SEED_2, SEED_1, MINIMAX, ELEVENLABS, AMAZON, GATEWAY)
        }
        val groups = java.util.ArrayList<String?>()
        if (options(SEED_2, character).size > 0) groups.add(SEED_2)
        if (options(SEED_1, character).size > 0) groups.add(SEED_1)
        if (options(MINIMAX, character).isNotEmpty()) groups.add(MINIMAX)
        if (options(ELEVENLABS, character).isNotEmpty()) groups.add(ELEVENLABS)
        if (options(AMAZON, character).size > 0) groups.add(AMAZON)
        if (character != 19) groups.add(GOOGLE)
        groups.add(GATEWAY)
        return groups.toArray<String>(Array<String>(0) { "" })
    }

    fun options(group: String?, character: Int): Array<Array<String>> {
        if (group == MINIMAX || group == ELEVENLABS) {
            return editableVoices(group, character)
        }
        if (SEED_2 == group) {
            when (character) {
                3 -> return voices(SEED_2_COMMON, "지훈")
                8 -> return voices(SEED_2_COMMON, "Minimi")
                10 -> return voices(SEED_2_COMMON, "Vivi", "Mindy", "Jess", "Han")
                14 ->
                    return voices(
                        SEED_2_COMMON,
                        "Vivi",
                        "Mindy",
                        "Tracy",
                        "Jess",
                        "Pinky",
                        "Felipe",
                        "Sandy",
                    )
                15 -> return voices(SEED_2_COMMON, "Mindy", "Jess")
                16 -> return voices(SEED_2_COMMON, "Maurice")
                17 -> return voices(SEED_2_COMMON, "Sven")
                else ->
                    return if (AppSettings.isOtherLanguage(character)) emptyArray<Array<String>>()
                    else
                        SEED_2_COMMON
                            .filterNot { SEED_2_HELPER_ONLY_NAMES.contains(it[0]) }
                            .toTypedArray()
            }
        }
        if (SEED_1 == group) {
            when (character) {
                7 -> return voices(SEED_1_COMMON, "Cantonese")
                8 -> return voices(SEED_1_COMMON, "さとみ", "まさお", "つき", "あけみ", "ひかる")
                14 -> return voices(SEED_1_COMMON, "かずね", "はるこ", "ひろし", "さとみ", "まさお", "つき", "Lucia")
                else ->
                    return if (AppSettings.isOtherLanguage(character)) emptyArray<Array<String>>()
                    else
                        SEED_1_COMMON
                            .filterNot { SEED_1_HELPER_ONLY_NAMES.contains(it[0]) }
                            .toTypedArray()
            }
        }
        if (OPENAI == group) return OPENAI_VOICES
        if (AMAZON == group) {
            when (character) {
                3 -> return voices(AMAZON_VOICES, "Seoyeon")
                8 -> return voices(AMAZON_VOICES, "Mizuki", "Takumi")
                11 -> return voices(AMAZON_VOICES, "Aditi")
                14 -> return voices(AMAZON_VOICES, "Conchita", "Lucia", "Enrique")
                15 -> return voices(AMAZON_VOICES, "Camila", "Vitoria", "Ricardo")
                16 -> return voices(AMAZON_VOICES, "Celine", "Léa", "Mathieu")
                17 -> return voices(AMAZON_VOICES, "Marlene", "Vicki", "Hans")
                18 -> return voices(AMAZON_VOICES, "Carla", "Bianca", "Giorgio")
                19 -> return voices(AMAZON_VOICES, "Tatyana", "Maxim")
                else ->
                    return if (AppSettings.isOtherLanguage(character)) emptyArray<Array<String>>()
                    else voices(AMAZON_VOICES, "Matthew")
            }
        }
        if (GOOGLE == group && AppSettings.isOtherLanguage(character)) {
            val locale =
                if (character == 7) "yue-HK"
                else if (character == 13) "ar-XA" else AppSettings.languageFor(character)
            val google = Array<Array<String>>(GOOGLE_NAMES.size, { Array<String>(3) { "" } })
            for (i in GOOGLE_NAMES.indices) {
                google[i] =
                    arrayOf<String>(GOOGLE_NAMES[i], locale + "-Chirp3-HD-" + GOOGLE_NAMES[i], "")
            }
            return google
        }
        return emptyArray<Array<String>>()
    }

    private fun voices(pool: Array<Array<String>>, vararg names: String): Array<Array<String>> {
        val result = arrayOfNulls<Array<String>?>(names!!.size)
        for (i in names!!.indices) {
            for (voice in pool!!) {
                if (voice!![0] == names!![i]) {
                    result[i] = voice
                    break
                }
            }
            if (result[i] == null) {
                Log.e("TtsVoices", "[VoiceChatDemo] The requested voice was not found in the catalogue.")
                throw IllegalArgumentException("未知音色: " + names!![i])
            }
        }
        return result.requireNoNulls()
    }

    fun id(group: String?, character: Int, name: String?): String {
        for (voice in options(group, character)) {
            if (voice!![0] == name) return voice!![1]
        }
        Log.e("TtsVoices", "[VoiceChatDemo] The selected TTS model does not support this voice.")
        throw IllegalArgumentException("当前 TTS 模型不支持该音色")
    }
}
