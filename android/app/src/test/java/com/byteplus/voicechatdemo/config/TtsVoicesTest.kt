package com.byteplus.voicechatdemo.config

import android.util.Log
import io.mockk.*
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

class TtsVoicesTest {
    @Before fun setUp() {
        mockkStatic(Log::class)
        every { Log.e(any(), any()) } returns 0
    }

    @After fun tearDown() = unmockkAll()

    @Test fun testGroups_DefaultLanguageProviders_BitsUT() {
        assertArrayEquals(arrayOf(TtsVoices.SEED_2, TtsVoices.SEED_1, TtsVoices.MINIMAX, TtsVoices.ELEVENLABS,
            TtsVoices.AMAZON, TtsVoices.GATEWAY), TtsVoices.groups(0))
    }

    @Test fun testOptions_EditableProvidersMatchWebLanguageCatalogs_BitsUT() {
        val minimaxCounts = listOf(8, 8, 8, 5, 8, 8, 8, 4, 5, 1, 5, 3, 4, 2, 3, 2, 2, 2, 2, 2)
        val elevenLabsCounts = listOf(4, 4, 4, 2, 4, 4, 4, 0, 2, 2, 2, 2, 0, 2, 2, 2, 2, 2, 2, 2)
        for ((group, counts) in listOf(TtsVoices.MINIMAX to minimaxCounts, TtsVoices.ELEVENLABS to elevenLabsCounts)) {
            for (character in 0..19) {
                val voices = TtsVoices.options(group, character)
                assertEquals("$group $character", counts[character], voices.size)
                assertEquals("$group $character", voices.isNotEmpty(), TtsVoices.groups(character).contains(group))
                for (voice in voices) {
                    assertEquals(voice[1], TtsVoices.id(group, character, voice[0]))
                }
            }
        }
        assertEquals("male-qn-qingse", TtsVoices.options(TtsVoices.MINIMAX, 0)[0][1])
        assertEquals("bhJUNIXWQQ94l8eI2VUf", TtsVoices.options(TtsVoices.ELEVENLABS, 0)[0][1])
        assertEquals("French_Female_News Anchor", TtsVoices.options(TtsVoices.MINIMAX, 16)[1][1])
        assertEquals("8jHHF8rMqMlg8if2mOUe", TtsVoices.options(TtsVoices.ELEVENLABS, 3)[0][1])
        assertThrows(IllegalArgumentException::class.java) {
            TtsVoices.id(TtsVoices.MINIMAX, 8, "male-qn-qingse")
        }
        assertThrows(IllegalArgumentException::class.java) {
            TtsVoices.id(TtsVoices.ELEVENLABS, 12, "H9eYlNHpm1vah6PPgYAk")
        }
    }

    @Test fun testMinimaxLanguage_MatchesWebLanguageBoost_BitsUT() {
        val expected = listOf(
            "auto", "auto", "auto", "Korean", "auto", "auto", "auto",
            "Chinese,Yue", "Japanese", "Vietnamese", "Indonesian", "Hindi",
            "Thai", "Arabic", "Spanish", "Portuguese", "French", "German", "Italian", "Russian",
        )
        for (character in expected.indices) {
            assertEquals(character.toString(), expected[character], TtsVoices.minimaxLanguage(character))
        }
    }

    @Test fun testGroups_OnlyAdvertisesAvailableVoiceCatalogs_BitsUT() {
        for (index in 0..19) {
            for (group in TtsVoices.groups(index)) {
                if (group != TtsVoices.GATEWAY) assertTrue("$index $group", TtsVoices.options(group, index).isNotEmpty())
            }
        }
        assertFalse(TtsVoices.groups(19).contains(TtsVoices.GOOGLE))
    }

    @Test fun testOptions_LanguageSpecificCatalogs_BitsUT() {
        assertEquals(listOf("Cantonese"), TtsVoices.options(TtsVoices.SEED_1, 7).map { it[0] })
        assertEquals(listOf("Seoyeon"), TtsVoices.options(TtsVoices.AMAZON, 3).map { it[0] })
        assertTrue(TtsVoices.options(TtsVoices.SEED_2, 9).isEmpty())
        assertTrue(TtsVoices.options("unknown", 0).isEmpty())
        assertTrue(TtsVoices.options(TtsVoices.GATEWAY, 0).isEmpty())
    }

    @Test fun testOptions_CommonCharactersExcludeLanguageHelperVoices_BitsUT() {
        val helperOnly =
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
        for (character in listOf(0, 1, 2, 4, 5, 6)) {
            val names = TtsVoices.options(TtsVoices.SEED_1, character).map { it[0] }
            assertTrue(character.toString(), names.none { helperOnly.contains(it) })
        }
        val seedTwoHelperOnly =
            setOf("Minimi", "지훈", "Han", "Felipe", "Maurice", "Sven")
        for (character in listOf(0, 1, 2, 4, 5, 6)) {
            val names = TtsVoices.options(TtsVoices.SEED_2, character).map { it[0] }
            assertTrue(character.toString(), names.none { seedTwoHelperOnly.contains(it) })
        }
    }

    @Test fun testOptions_GoogleLocaleOverrides_BitsUT() {
        assertEquals("yue-HK-Chirp3-HD-Aoede", TtsVoices.id(TtsVoices.GOOGLE, 7, "Aoede"))
        assertEquals("ar-XA-Chirp3-HD-Aoede", TtsVoices.id(TtsVoices.GOOGLE, 13, "Aoede"))
        assertEquals("fr-FR-Chirp3-HD-Aoede", TtsVoices.id(TtsVoices.GOOGLE, 16, "Aoede"))
        assertTrue(TtsVoices.options(TtsVoices.GOOGLE, 0).isEmpty())
    }

    @Test fun testId_ResolvesVoiceNames_BitsUT() {
        assertEquals("alloy", TtsVoices.id(TtsVoices.OPENAI, 0, "Alloy"))
        assertEquals("zh_female_liuchangnv_uranus_bigtts", TtsVoices.id(TtsVoices.SEED_2, 0, "Pearl"))
    }

    @Test fun testId_UnsupportedVoiceThrows_BitsUT() {
        assertThrows(IllegalArgumentException::class.java) { TtsVoices.id(TtsVoices.SEED_1, 7, "Pearl") }
        assertThrows(IllegalArgumentException::class.java) { TtsVoices.id(null, 0, null) }
    }
}
