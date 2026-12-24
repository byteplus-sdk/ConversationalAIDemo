// Copyright (c) 2026 BytePlus Pte. Ltd
// SPDX-License-Identifier: Apache-2.0

import Foundation
import SwiftUI

struct ProfileStripGeometry: Equatable {
    var frame: CGRect = .zero
    var step: CGFloat = 1
}

struct ProfileStripGeometryKey: PreferenceKey {
    static var defaultValue = ProfileStripGeometry()

    static func reduce(value: inout ProfileStripGeometry, nextValue: () -> ProfileStripGeometry) {
        value = nextValue()
    }
}

/**
 ProfileCirclesView presents selectable character portraits and an all link.
 */
struct ProfileCirclesView: View {
    // MARK: - Constants

    private static let visibleCircleCount = 5
    private static let trailingCircleColor = Color(red: 0, green: 0, blue: 0)

    // MARK: - View State

    /** the carousel state supplying character order and selection */
    let carousel: ProfileCarousel
    /** the normalized preview offset during a swipe */
    var dragProgress: CGFloat = 0
    /** the optional character shown instead of the carousel strip */
    var singleProfile: CircleProfile? = nil
    /** the action invoked when a carousel position is selected */
    let selectPosition: (Int) -> Void
    /** the action that opens the complete character picker */
    let showAll: () -> Void

    // MARK: - View

    /** the portrait selector or single-character presentation */
    var body: some View {
        GeometryReader { geometry in
            let gap: CGFloat = 12
            let overlap: CGFloat = 0.35
            let widthInDiameters =
                CGFloat(Self.visibleCircleCount + 1)
                - CGFloat(Self.visibleCircleCount - 1) * overlap
            let diameter = min(100, max(0, (geometry.size.width - gap) / widthInDiameters))

            HStack(spacing: gap) {
                if let profile = singleProfile {
                    Image(profile.circleImage ?? profile.image, bundle: DemoResources.bundle)
                        .resizable()
                        .scaledToFill()
                        .frame(
                            width: diameter,
                            height: diameter * (profile.circleImage == nil ? 1.3 : 1),
                            alignment: .top
                        )
                        .frame(width: diameter, height: diameter, alignment: .top)
                        .clipShape(Circle())
                        .demoOverlay {
                            Circle().strokeBorder(.white, lineWidth: 1)
                        }
                        .demoOverlay {
                            Circle()
                                .strokeBorder(.purple, lineWidth: 2)
                                .padding(-1)
                        }
                        .padding(1)
                        .accessibilityLabel("\(profile.name) profile")
                        .accessibilityAddTraits(.isSelected)
                } else {
                    if !carousel.regularProfiles.isEmpty {
                        ProfileCircleStrip(
                            carousel: carousel,
                            position: CGFloat(carousel.position) - dragProgress,
                            selectedPosition: carousel.temporaryProfile == nil ? carousel.position : nil,
                            diameter: diameter,
                            step: diameter * (1 - overlap),
                            select: selectPosition
                        )
                        .frame(width: diameter * (1 + 4 * (1 - overlap)), height: 106)
                        .clipped()
                        .background(GeometryReader { strip in
                            Color.clear.preference(
                                key: ProfileStripGeometryKey.self,
                                value: ProfileStripGeometry(
                                    frame: strip.frame(in: .named("ProfileSwipeSpace")),
                                    step: diameter * (1 - overlap)
                                )
                            )
                        })
                    }

                    Button(action: showAll) {
                        Circle()
                            .fill(Self.trailingCircleColor)
                            .frame(width: diameter, height: diameter)
                            .demoOverlay {
                                Circle()
                                    .strokeBorder(.white, lineWidth: 1)
                            }
                            .demoOverlay {
                                Text("All")
                                    .font(.system(size: diameter * 0.3, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .contentShape(Circle())
                    }
                    .buttonStyle(SolidCircleButtonStyle())
                    .accessibilityLabel("All characters")
                }
            }
            .frame(
                width: geometry.size.width,
                height: geometry.size.height,
                alignment: singleProfile == nil ? .center : .leading
            )
            .clipped()
        }
        .frame(height: 106)
    }
}

/**
 ProfileCircleStrip animates the five portraits around a carousel position.
 */
private struct ProfileCircleStrip: View {
    let carousel: ProfileCarousel
    var position: CGFloat
    let selectedPosition: Int?
    let diameter: CGFloat
    let step: CGFloat
    let select: (Int) -> Void

    // MARK: - View

    var body: some View {
        let center = Int(position.rounded())
        ZStack {
            // Buffer neighboring identities while their offsets animate together.
            ForEach((center - 4)...(center + 4), id: \.self) { index in
                let profile = CircleProfile.at(position: index, in: carousel.regularProfiles)
                let distance = CGFloat(index) - position
                let isSelected = index == selectedPosition
                Button {
                    select(index)
                } label: {
                    Image(profile.image, bundle: DemoResources.bundle)
                        .resizable()
                        .scaledToFill()
                        // Show the upper half of a double-height portrait.
                        .frame(width: diameter, height: diameter * 1.3, alignment: .top)
                        .frame(width: diameter, height: diameter, alignment: .top)
                        .clipShape(Circle())
                        .demoOverlay {
                            Circle().strokeBorder(.white, lineWidth: 1)
                        }
                        .demoOverlay {
                            if isSelected {
                                Circle()
                                    .strokeBorder(.purple, lineWidth: 2)
                                    .padding(-1)
                                    .transition(.identity)
                            }
                        }
                        .contentShape(Circle())
                        .id(profile.id)
                        .transition(.identity)
                }
                .buttonStyle(SolidCircleButtonStyle())
                .offset(x: distance * step)
                .opacity(abs(distance) <= 2.5 ? 1 : 0)
                .allowsHitTesting(abs(distance) <= 2.5)
                .zIndex(isSelected ? 1 : -Double(abs(distance)))
                .accessibilityLabel("\(profile.name) profile")
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                .accessibilityHidden(abs(distance) > 2.5)
            }
        }
    }
}

/**
 SolidCircleButtonStyle preserves portrait appearance during button presses.
 */
private struct SolidCircleButtonStyle: ButtonStyle {
    // MARK: - ButtonStyle

    /** Returns the portrait label without a pressed-state appearance change. */
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

#if DEBUG
private struct ProfileCirclesView_Previews: PreviewProvider {
    static var previews: some View {
        ProfileCirclesView(
            carousel: ProfileCarousel(),
            selectPosition: { _ in },
            showAll: {}
        )
        .padding(24)
    }
}
#endif
