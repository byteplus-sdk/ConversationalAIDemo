# BytePlus RTC Conversational AI Android Demo

## Background

A native Android demo for real-time conversations with AI agents using BytePlus
RTC. It supports cascade and end-to-end modes, configurable roles, models and
voices, live subtitles, camera and screen sharing, and optional digital avatars.
Agent requests are handled through a backend proxy.

## Run

- Android Studio, JDK 17+, and Android SDK 35.
- A device or emulator running Android 7.0+ (API 24).
- BytePlus RTC SDK `3.60.108.2900`, downloaded automatically by Gradle.
- A reachable proxy configured for RTC and AI services. Its URL is set in
  `SessionBackend.PROXY` in `session/SessionController.kt`.

Open this directory in Android Studio, sync Gradle, and run the `app` module.
Alternatively, set `JAVA_HOME` to your JDK and run from this directory:

```bash
./gradlew :app:assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

Launch the app, grant microphone permission, and tap **Call Now**.

## Files

Paths below are relative to `app/src/main/java/com/byteplus/voicechatdemo/`.

| Path                           | Responsibility                                                                |
| ------------------------------ | ----------------------------------------------------------------------------- |
| `MainActivity.kt`              | Activity lifecycle, navigation, permissions, and component wiring             |
| `ui/HomeScreen.kt`             | Home page, character swiping, and shared view builders                        |
| `ui/SettingsScreen.kt`         | Settings pages, character selection, and MCP editing                          |
| `ui/ModelSettingsScreen.kt`    | Model, voice, Gateway, and avatar selection                                   |
| `ui/CallScreen.kt`             | Call UI, subtitles, status, and video preview layouts                         |
| `session/SessionController.kt` | Call lifecycle, RTC/Agent coordination, Agent readiness, and timeout handling |
| `session/RtcController.kt`     | AppId/Token retrieval, RTC rooms, audio, camera, and screen capture           |
| `session/AgentController.kt`   | Agent configuration, validation, and start/stop requests                      |
| `config/AppSettings.kt`        | Settings, role presets, and local preferences                                 |
| `config/TtsVoices.kt`          | Voice catalogs and provider/language lookup                                   |

## Tests

Tests follow the production package structure and do not start real RTC/Agent calls.

### Unit Tests (UT)

JVM unit tests use JUnit 4 and MockK and do not require a device or emulator.
Files are under `app/src/test/java/com/byteplus/voicechatdemo/`:

- `config/AppSettingsTest.kt`
- `config/TtsVoicesTest.kt`
- `session/AgentControllerTest.kt`
- `session/RtcControllerTest.kt`
- `session/SessionBackendTest.kt`
- `session/SessionControllerTest.kt`
- `ui/SettingsScreenTest.kt`
- `ui/ModelSettingsScreenTest.kt`

These cover settings, voices, Agent requests, RTC credentials, session logic,
and UI helper logic. Run all UTs from `app/android/`:

```bash
./gradlew :app:testDebugUnitTest
```

In Android Studio, right-click a test file or the test package under
`app/src/test/java/` and select **Run**.

### UI Tests

UI tests use AndroidX Test and Espresso. Files are under
`app/src/androidTest/java/com/byteplus/voicechatdemo/`:

- `MainActivityUiTest.kt`
- `ui/CallScreenUiTest.kt`

These cover navigation, settings, model/voice selection, call status, and
subtitles. Start an emulator or connect an Android device (API 24+) with USB
debugging enabled, then run all UI tests from `app/android/`:

```bash
adb devices
./gradlew :app:connectedDebugAndroidTest
```

Make sure `adb devices` lists the target as `device` before running the tests.
In Android Studio, right-click a test file or the test package under
`app/src/androidTest/java/`, select **Run**, and choose the device or emulator.

## Logs

Search `[VoiceChatDemo]` in Android Studio Logcat to find app logs. Tags identify
the source module; explicit exceptions are logged at Error level.

Search `conv_received` for conversation-state messages (Debug builds only).
Logs include the received JSON fields, such as `Stage` and `ErrorInfo`, with
sensitive fields redacted. Non-empty `ErrorInfo` uses Error level; other messages
use Debug level. Long messages are split into numbered `part=1/N` entries.
