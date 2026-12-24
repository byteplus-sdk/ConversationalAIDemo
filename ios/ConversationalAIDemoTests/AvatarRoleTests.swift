import Testing
@testable import ConversationalAIDemo

/** Avatar request identity is determined by the selected role, never by stale fields of another role. */
@Suite("AvatarRole contracts")
struct AvatarRoleTests {
    @Suite("Selection and validation")
    struct SelectionAndValidationTests {
        @Test("Default role requires no avatar")
        func defaultsToNone() {
            let role = AvatarRole()
            #expect(role.category == .none)
            #expect(role.isValid)
            #expect(role.requestID == "")
            #expect(role.displayName == "None")
        }

        @Test("The Akool preset identifies Alinna")
        func akoolPresetUsesAlinnaRequestID() {
            let role = AvatarRole(category: .akool)
            #expect(role.isValid)
            #expect(role.requestID == "dvp_Alinna_realisticbg_20241224")
            #expect(role.displayName == "Akool Avatar")
        }

        @Test(
            "Custom role requires a provider and nonblank ID",
            arguments: [
                (nil as AvatarRole.Provider?, "", false), (nil, "test-avatar", false),
                (.akool, " \n", false), (.akool, " test-avatar \n", true),
            ]
        )
        func customRequiresAkoolProviderAndTrimmedID(provider: AvatarRole.Provider?, id: String, valid: Bool) {
            let role = AvatarRole(category: .custom, provider: provider, digitalAvatarID: id)
            #expect(role.isValid == valid)
            #expect(role.digitalAvatarID == id)
        }

        @Test("Custom display and request use the trimmed ID")
        func customDisplayAndRequestUseTrimmedID() {
            let role = AvatarRole(category: .custom, provider: .akool, digitalAvatarID: " \t test-avatar \n")
            #expect(role.trimmedID == "test-avatar")
            #expect(role.requestID == "test-avatar")
            #expect(role.displayName == "test-avatar")
            #expect(AvatarRole(category: .custom).displayName == "My AI Avatar")
        }

        @Test(
            "Unused custom input cannot change None or preset identity",
            arguments: [
                (AvatarRole.Category.none, "", "None"),
                (.akool, "dvp_Alinna_realisticbg_20241224", "Akool Avatar"),
            ]
        )
        func noneAndPresetIgnoreUnusedCustomFields(category: AvatarRole.Category, id: String, name: String) {
            let role = AvatarRole(category: category, provider: nil, digitalAvatarID: "stale-avatar")
            #expect(role.isValid)
            #expect(role.requestID == id)
            #expect(role.displayName == name)
        }

        @Test("The avatar catalogue contains only the supported roles")
        func catalogueContainsOnlyCurrentAvatarChoices() {
            #expect(AvatarRole.Category.allCases == [.none, .akool, .custom])
            #expect(AvatarRole.Provider.allCases == [.akool])
            #expect(AvatarRole.Preset.allCases == [.akool])
            #expect(AvatarRole.Preset.akool.subtitle == "Akool Avatar")
            #expect(AvatarRole.Preset.akool.iconName == "customLogo")
            #expect(AvatarRole.Category.none.iconName == nil)
            #expect(AvatarRole.Category.akool.iconName == "customLogo")
            #expect(AvatarRole.Category.custom.iconName == "customLogo")
        }
    }
}
