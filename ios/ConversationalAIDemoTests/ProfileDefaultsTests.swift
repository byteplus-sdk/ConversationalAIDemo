import Foundation
import Testing
@testable import ConversationalAIDemo

/** Preset contracts preserve role-specific defaults, artwork, and language-appropriate choices without provider calls. */
@Suite("Profile default contracts")
struct ProfileDefaultsTests {
    @Suite("Regular presets")
    struct RegularPresetTests {
        @Test("Every regular preset uses its documented mode, selections, and artwork", arguments: ProfileTestFixtures.regular)
        func eachRegularProfileUsesExpectedModeSelectionsAndArtwork(contract: PresetProfileContract) {
            let profile = contract.profile
            let settings = profile.defaultSettings
            #expect(profile.id == .cascade(identifier: contract.identifier))
            #expect(profile.image == contract.image)
            #expect(profile.characterLanguage == .chineseEnglish)
            #expect(settings.mode == .cascade)
            #expect(settings.voiceType == .seedTTS2(voice: contract.voice))
            #expect(settings.llmModel == .modelArk(model: .seed21Turbo))
            #expect(settings.asrModel == .seedASR2(model: .seedASR2))
            #expect(settings.avatarRole.category == contract.avatar)
            ConfigurationTestFixtures.expectOptionsEqual(profile.configurationOptions, .standard)
        }

        @Test("Prompts and greetings retain their distinct character roles")
        func regularPromptsAndGreetingsRemainProfileSpecific() {
            for contract in ProfileTestFixtures.regular {
                #expect(contract.profile.defaultSettings.prompt.contains(contract.promptMarker))
                #expect(contract.profile.defaultSettings.welcomeSpeech.contains(contract.greetingMarker))
            }
            #expect(Set(CircleProfile.all.map { $0.defaultSettings.prompt }).count == 5)
            #expect(Set(CircleProfile.all.map { $0.defaultSettings.welcomeSpeech }).count == 5)
        }

        @Test("Tutor selects Alinna while base settings require no avatar")
        func aiTutorUsesAkoolAlinnaWhileBaseSettingsUseNone() {
            let tutor = CircleProfile.aiTutor.defaultSettings.avatarRole
            #expect(tutor.category == .akool)
            #expect(tutor.requestID == "dvp_Alinna_realisticbg_20241224")
            #expect(AppSettings().avatarRole.category == .none)
            #expect(AppSettings().avatarRole.requestID == "")
        }

        @Test("Presets do not unexpectedly enable search or MCP")
        func presetsDoNotEnableSearchOrMCPUnexpectedly() {
            for profile in CircleProfile.all + CircleProfile.otherLanguageProfiles + [.endToEnd, .customize] {
                #expect(!profile.defaultSettings.webSearch)
                #expect(profile.defaultSettings.mcpItems.isEmpty)
            }
        }
    }

    @Suite("Realtime preset")
    struct RealtimePresetTests {
        @Test("Realtime defaults select the supported end-to-end Alloy route")
        func realtimeDefaultsUseEndToEndAndAlloy() {
            let settings = CircleProfile.endToEnd.defaultSettings
            #expect(settings.mode == .endToEnd)
            #expect(settings.selectedCharacterID == .endToEnd)
            #expect(settings.voiceType == .realtime(voice: .alloy))
            #expect(settings.avatarRole.category == .none)
            #expect(settings.prompt.contains("humorous and considerate friend"))
            #expect(settings.welcomeSpeech.contains("BytePlus"))
            ConfigurationTestFixtures.expectOptionsEqual(CircleProfile.endToEnd.configurationOptions, .endToEnd)
        }

        @Test("Realtime has its own identity and artwork, not a sixth regular circle")
        func realtimeIdentityAndArtworkRemainSeparateFromRegularCircles() {
            let profile = CircleProfile.endToEnd
            #expect(profile.id == .endToEnd)
            #expect(profile.image == "backgroundE2E")
            #expect(profile.circleImage == "profileE2E")
            #expect(CircleProfile.all.count == 5)
            #expect(!CircleProfile.all.contains { $0.id == .endToEnd })
        }
    }

    @Suite("Other-language presets")
    struct OtherLanguagePresetTests {
        @Test("Every language has a unique helper in the other-language group")
        func everyLanguageHasUniqueMatchingHelperProfile() {
            let profiles = CircleProfile.otherLanguageProfiles
            #expect(profiles.count == 14)
            #expect(profiles.map(\.id) == ProfileTestFixtures.languages.map(\.id))
            #expect(Set(profiles.map(\.id)).count == 14)
            #expect(profiles.allSatisfy { $0.characterLanguage == .other })
        }

        @Test("Language helpers select cascade, GPT-4o, and their language-specific ASR and voice", arguments: ProfileTestFixtures.languages)
        func usesCascadeGPT4oAndLanguageSpecificSpeechDefaults(contract: LanguageProfileContract) throws {
            let profile = try #require(CircleProfile.character(withID: contract.id))
            let settings = profile.defaultSettings
            #expect(settings.mode == .cascade)
            #expect(settings.llmModel == .openAI(model: .gpt4o))
            #expect(settings.asrModel == contract.defaultASR)
            #expect(settings.asrLanguage == contract.locale)
            #expect(settings.selectedCharacterID == contract.id)
            #expect(settings.voiceType == contract.defaultVoice)
        }

        @Test("Language helpers use no avatar, an explicit response language, and a nonempty greeting", arguments: ProfileTestFixtures.languages)
        func usesNoAvatarLanguagePromptAndNonemptyLanguageGreeting(contract: LanguageProfileContract) throws {
            let profile = try #require(CircleProfile.character(withID: contract.id))
            #expect(profile.defaultSettings.avatarRole.category == .none)
            #expect(profile.defaultSettings.prompt.contains("Respond in \(contract.language.rawValue)"))
            #expect(!profile.defaultSettings.welcomeSpeech.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(profile.image == "defaultProfile")
        }

        @Test("Every default voice belongs to the character's allowed catalogue", arguments: ProfileTestFixtures.languages)
        func defaultVoiceBelongsToItsLanguageOptions(contract: LanguageProfileContract) throws {
            let profile = try #require(CircleProfile.character(withID: contract.id))
            let voices = try #require(profile.configurationOptions.tts[contract.defaultVoice.category])
            #expect(voices.contains(contract.defaultVoice))
            #expect(profile.defaultSettings.voiceType == contract.defaultVoice)
        }
    }
}
