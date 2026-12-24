// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/**
 VoiceTypeSettingsView presents the voice choices allowed in realtime mode.
 */
struct VoiceTypeSettingsView: View {
    /** the voice currently selected for the realtime call */
    @Binding var selection: VoiceType
    /** the voice choices available to the realtime character */
    let options: [VoiceCategory: [VoiceType]]

    /** the realtime voice selector with its navigation title */
    var body: some View {
        VoiceSelectionView(selection: $selection, options: options)
            .navigationTitle("VoiceType")
    }
}

#if DEBUG
    private struct VoiceTypeSettingsView_Previews: PreviewProvider {
        static var previews: some View {
            DemoNavigationView {
                VoiceTypeSettingsView(
                    selection: .constant(.realtime(voice: .alloy)),
                    options: CharacterConfigurationOptions.endToEnd.tts
                )
            }
        }
    }
#endif
