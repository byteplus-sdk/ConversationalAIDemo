// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/**
 SlidingBackground interpolates artwork between adjacent carousel positions.
 */
struct SlidingBackground<Content: View>: View {
    /** the fractional carousel position used to offset adjacent artwork */
    var position: CGFloat
    private let content: (Int) -> Content

    /** Creates a sliding background with artwork supplied for each position. */
    init(position: CGFloat, @ViewBuilder content: @escaping (Int) -> Content) {
        self.position = position
        self.content = content
    }

    // MARK: - View

    /** the clipped artwork layers for the current fractional position */
    var body: some View {
        GeometryReader { geometry in
            let center = Int(position.rounded())

            ZStack(alignment: .topLeading) {
                // Keep neighbors alive across release; animate offsets, not view replacement.
                ForEach((center - 2)...(center + 2), id: \.self) { index in
                    layer(for: index, size: geometry.size)
                        .offset(x: (CGFloat(index) - position) * geometry.size.width)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /** Creates a sized artwork layer with identity fixed to its position. */
    private func layer(for position: Int, size: CGSize) -> some View {
        content(position)
            .id(position)
            .transition(.identity)
            .frame(width: size.width, height: size.height)
            .clipped()
            .compositingGroup()
    }

}
