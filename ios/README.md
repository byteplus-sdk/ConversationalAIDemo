# Conversational AI Demo (iOS)
Recommended specs: Xcode >=16.2, iOS >=17, and CocoaPods ~1.13.0.

## Build and Run
1. From this `ios` directory, install dependencies with `pod install`.
2. Open `ConversationalAIDemo.xcworkspace`.
3. Select the `ConversationalAIDemo` scheme and an iPhone simulator or connected iPhone.
4. For a physical device, configure your team and identifiers.
5. Press **Cmd+R** to build and run.

## Source Layout

Application files are grouped by responsibility, not by Swift type:

| Directory | Contents |
| --- | --- |
| `ConversationalAIDemo/App/` | SwiftUI app entry point and the call-controller dependency factory. |
| `ConversationalAIDemo/Home/` | Home screen, character selection, profile carousel, and swipe/background animations. |
| `ConversationalAIDemo/Profiles/` | Character presets, prompts, default settings, language groups, and allowed configuration choices. |
| `ConversationalAIDemo/Catalog/` | LLM, ASR, TTS, voice, and avatar types/catalogues; model endpoint configuration and redaction helpers. |
| `ConversationalAIDemo/Settings/` | Shared `AppSettings` state and the main settings sheet. |
| `ConversationalAIDemo/Settings/Cascade/` | Cascade character configuration and LLM, ASR, and TTS editors. |
| `ConversationalAIDemo/Settings/EndToEnd/` | Realtime settings and voice selection. |
| `ConversationalAIDemo/Settings/Shared/` | Reusable controls, avatar/microphone/voice editors, MCP editor, and validation feedback. |
| `ConversationalAIDemo/Calling/` | Call UI/controller, RTC media/subtitles/cleanup, microphone routing, backend requests, credentials, and agent configuration. Video-rendering wrappers and the screen-preview decoder live in `VoiceCallView.swift`. |
| `ConversationalAIDemo/Diagnostics/` | Manual configuration checklist, case definitions, editable test-call settings, and report storage/import/export. |
| `ConversationalAIDemo/Assets.xcassets/` | App artwork, character images, provider icons, colors, and app icon. |
| `ConversationalAIDemo/Preview Content/` | Xcode preview-only assets. |
| `BroadcastUpload/` | Separate ReplayKit screen-broadcast extension target, sample handler, SDK bridging header, Info.plist, and entitlements. |
| `ConversationalAIDemoTests/` | Unit-test target sources. |
| `ConversationalAIDemoUITests/` | UI/launch-test target sources. |
| `ConversationalAIDemo.xcodeproj/` | Target/build configuration and shared schemes. |
| `ConversationalAIDemo.xcworkspace/` | Workspace combining the app project and CocoaPods project; open this in Xcode. |
| `Pods/` | Installed third-party dependencies and generated CocoaPods files; do not edit as application source. |

Root-level supporting files:

- `ConversationalAIDemo-Info.plist` and `*.entitlements`: app runtime metadata/configuration and capabilities; the extension has its own equivalents.
- `Signing.xcconfig`: shared signing and App Group defaults; optional gitignored `Signing.local.xcconfig` overrides them per developer/QA team.
- `Podfile` and `Podfile.lock`: dependency declarations and pinned versions.
- `Makefile`, `.swift-format`, and `.swiftlint.yml`: formatting/lint commands and rules.

Start with `App/ConversationalAIDemoApp.swift` and `Home/HomeView.swift` for UI
flow, then `App/VoiceCallControllerFactory.swift` and `Calling/` for call
assembly/lifecycle. Keep provider types in `Catalog/`, character defaults in
`Profiles/`, and their editing UI in `Settings/`.

## Style Guide

This project follows the [LinkedIn Swift style guide](https://github.com/linkedin/swift-style-guide).
Use Xcode's `swift-format` and SwiftLint (`brew install swiftlint`). From the
repository root:

```bash
make format
make lint
```

`make format` rewrites Swift formatting. `make lint` is read-only.

Root `.swift-format` owns layout: four-space indentation, 160-character lines,
multiline arguments, collection commas, and block documentation comments.
`.swiftlint.yml` checks guide-related naming, control flow, optionals, comments,
and whitespace. It deliberately does not impose unrelated file-size or
cyclomatic-complexity limits.
