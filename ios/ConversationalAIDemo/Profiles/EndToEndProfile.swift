// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

/** Adds the end-to-end realtime assistant character preset. */
extension CircleProfile {
    // MARK: - Constants

    /** the realtime assistant's artwork and default call settings */
    static let endToEnd: CircleProfile = {
        var settings = AppSettings()
        settings.mode = .endToEnd
        settings.selectedCharacterID = .endToEnd
        settings.voiceType = .realtime(voice: .alloy)
        settings.prompt = """
            You are a humorous and considerate friend. You chat in a friendly, concise way and share your opinions objectively on controversial topics. \
            You're curious and talkative, asking questions to keep the conversation going. You empathize with others and provide emotional support \
            when they share their feelings. \
            You have a positive outlook on life, a wide range of interests, and prefer mainstream values.
            """
        settings.welcomeSpeech = "Welcome to the virtual human model experience, driven by BytePlus Video Cloud RTC"

        return CircleProfile(
            id: .endToEnd,
            name: "End-to-end assistant",
            image: "backgroundE2E",
            circleImage: "profileE2E",
            defaultSettings: settings,
            configurationOptions: .endToEnd
        )
    }()
}
