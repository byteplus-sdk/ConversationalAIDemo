// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/** ProfileSwipeHintView shows the hand gesture used to change characters. */
struct ProfileSwipeHintView: View {
    // MARK: - Constants

    /** the fraction of the screen width covered by the hint gesture */
    static let dragFraction: CGFloat = 0.16

    /** the normalized progress of the demonstrated swipe */
    var progress: CGFloat

    // MARK: - View

    /** the noninteractive hand illustration positioned by swipe progress */
    var body: some View {
        GeometryReader { geometry in
            let handY = geometry.size.height * 0.5

            Image(systemName: "hand.point.left")
                .font(.system(size: 48, weight: .medium))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.6), radius: 6, y: 2)
                .position(
                    x: geometry.size.width * (0.9 - Self.dragFraction * progress),
                    y: handY
                )
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Swipe left or right on the background to change profiles.")
    }
}
