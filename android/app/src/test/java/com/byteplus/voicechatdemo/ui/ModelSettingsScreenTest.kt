package com.byteplus.voicechatdemo.ui

import android.graphics.Color
import com.byteplus.voicechatdemo.UiState
import com.byteplus.voicechatdemo.config.AppSettings
import io.mockk.*
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test

class ModelSettingsScreenTest {
    private lateinit var models: ModelSettingsScreen

    @Before fun setUp() {
        mockkStatic(Color::class)
        every { Color.rgb(any<Int>(), any<Int>(), any<Int>()) } answers {
            (0xff shl 24) or (firstArg<Int>() shl 16) or (secondArg<Int>() shl 8) or thirdArg<Int>()
        }
        models = ModelSettingsScreen(mockk(), UiState(AppSettings()), mockk())
    }

    @After fun tearDown() = unmockkAll()

    @Test fun testIsArkModel_RecognizesCatalogEntries_BitsUT() {
        assertTrue(models.isArkModel(AppSettings().llmModel))
        assertTrue(models.isArkModel("Dola-Seed-2.0-mini | 260215"))
        assertFalse(models.isArkModel("ByteDance-Seed-1.6 | 250915"))
        assertFalse(models.isArkModel("GPT-4o"))
        assertFalse(models.isArkModel(null))
    }

    @Test fun testSupportsLlmTools_ArkAndCustomOnly_BitsUT() {
        assertTrue(models.supportsLlmTools(AppSettings().llmModel))
        assertTrue(models.supportsLlmTools("Custom"))
        assertFalse(models.supportsLlmTools("GPT-5.1"))
        assertFalse(models.supportsLlmTools("Gemini-2.5-pro"))
        assertFalse(models.supportsLlmTools(null))
    }

    @Test fun testLlmGroup_ClassifiesEachProvider_BitsUT() {
        assertEquals("ModelArk", models.llmGroup(AppSettings().llmModel))
        assertEquals("OpenAI", models.llmGroup("GPT-4o"))
        assertEquals("OpenAI", models.llmGroup("GPT-5.1"))
        assertEquals("Google", models.llmGroup("Gemini-2.5-pro"))
        assertEquals("Custom", models.llmGroup("Custom"))
    }

    @Test fun testAsrGroup_NormalizesLegacyAliases_BitsUT() {
        assertEquals("Seed ASR 2.0", models.asrGroup("BytePlus ModelArk"))
        assertEquals("Seed ASR 1.0", models.asrGroup("Custom"))
        assertEquals("AI Gateway", models.asrGroup("AI Gateway"))
        assertEquals("AWS Transcribe", models.asrGroup("AWS Transcribe"))
    }
}
