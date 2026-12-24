package com.byteplus.voicechatdemo

import android.content.Context
import android.content.SharedPreferences
import android.widget.Switch
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso.*
import androidx.test.espresso.action.ViewActions.click
import androidx.test.espresso.action.ViewActions.scrollTo
import androidx.test.espresso.assertion.ViewAssertions.*
import androidx.test.espresso.matcher.ViewMatchers.*
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.byteplus.voicechatdemo.config.AppSettings
import org.hamcrest.Matchers.allOf
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class MainActivityUiTest {
    private lateinit var scenario: ActivityScenario<MainActivity>
    private lateinit var preferences: SharedPreferences
    private var savedSettings: String? = null

    @Before fun setUp() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        preferences = context.getSharedPreferences("demo_settings", Context.MODE_PRIVATE)
        savedSettings = preferences.getString("settings", null)
        preferences.edit().remove("settings").commit()
        scenario = ActivityScenario.launch(MainActivity::class.java)
    }

    @After fun tearDown() {
        scenario.close()
        preferences.edit().putString("settings", savedSettings).commit()
    }

    private fun state(activity: MainActivity): UiState =
        MainActivity::class.java.getDeclaredField("state").apply { isAccessible = true }.get(activity) as UiState

    private fun openSettings() {
        onView(withText("\u2699")).perform(click())
        onView(withText("Settings")).check(matches(isDisplayed()))
    }

    private fun openCharacterConfig() {
        openSettings()
        onView(withText("Character configuration")).perform(scrollTo(), click())
        onView(withText("LLM \u00b7 Model")).check(matches(isDisplayed()))
    }

    private fun toggleSubtitle() {
        onView(allOf(isAssignableFrom(Switch::class.java),
            hasSibling(hasDescendant(withText("Subtitle"))))).perform(scrollTo(), click())
    }

    @Test fun homeShowsCallEntryWithoutStartingSession() {
        onView(withText("Call Now")).check(matches(isDisplayed()))
        scenario.onActivity { assertEquals("home", state(it).screen) }
    }

    @Test fun confirmSettingsPersistsSubtitleChoice() {
        openSettings()
        toggleSubtitle()
        onView(withText("Confirm")).perform(click())
        onView(withText("Call Now")).check(matches(isDisplayed()))
        scenario.onActivity {
            assertTrue(state(it).settings.subtitle)
            assertTrue(AppSettings.load(it).subtitle)
        }
    }

    @Test fun backDiscardsSubtitleDraft() {
        openSettings()
        toggleSubtitle()
        pressBack()
        openSettings()
        scenario.onActivity {
            assertFalse(state(it).draft.subtitle)
            assertFalse(state(it).settings.subtitle)
            assertFalse(AppSettings.load(it).subtitle)
        }
    }

    @Test fun realtimeModeUpdatesVisibleSectionsAndDefaultVoice() {
        openSettings()
        onView(withText("Current mode")).perform(click())
        onView(withText("End-to-end solution")).perform(click())
        onView(withText("End-to-end solution")).check(matches(isDisplayed()))
        onView(withText("AI character selection")).check(matches(withEffectiveVisibility(androidx.test.espresso.matcher.ViewMatchers.Visibility.GONE)))
        scenario.onActivity {
            assertTrue(state(it).draft.realtime)
            assertEquals("alloy", state(it).draft.voiceType)
            assertFalse(state(it).settings.realtime)
        }
        onView(withText("Current mode")).perform(click())
        onView(withText("Cascade mode")).perform(click())
        onView(withText("AI character selection")).check(matches(isDisplayed()))
        scenario.onActivity { assertEquals("Pearl", state(it).draft.voiceType) }
    }

    @Test fun llmSelectionUpdatesDraftAndSurvivesPageReturn() {
        openCharacterConfig()
        onView(withText("LLM \u00b7 Model")).perform(click())
        onView(withText("OpenAI")).perform(click())
        onView(withText("GPT-4o")).perform(click())
        scenario.onActivity {
            assertEquals("GPT-4o", state(it).draft.llmModel)
            assertNotEquals("GPT-4o", state(it).settings.llmModel)
        }
        pressBack()
        onView(withText("Character configuration")).perform(scrollTo(), click())
        onView(withText("GPT-4o")).check(matches(isDisplayed()))
    }

    @Test fun ttsSelectionUpdatesVoiceAndProvider() {
        openCharacterConfig()
        onView(withText("TTS \u00b7 VoiceType")).perform(click())
        onView(withText("OpenAI")).perform(click())
        onView(withText("Alloy")).perform(click())
        onView(withText("Alloy")).check(matches(isDisplayed()))
        scenario.onActivity {
            assertEquals("OpenAI", state(it).draft.ttsProvider)
            assertEquals("Alloy", state(it).draft.voiceType)
        }
    }

    @Test fun characterPageBackReturnsToSettingsThenHome() {
        openCharacterConfig()
        pressBack()
        onView(withText("Settings")).check(matches(isDisplayed()))
        pressBack()
        onView(withText("Call Now")).check(matches(isDisplayed()))
    }
}
