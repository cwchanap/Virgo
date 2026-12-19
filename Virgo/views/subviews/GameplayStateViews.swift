//
//  GameplayStateViews.swift
//  Virgo
//
//  HPA-1018 Step 6 — persistent gameplay chrome states: the loading card and
//  the inline MIDI / background-music alert bars.
//

import SwiftUI

/// Card content while gameplay is not prepared yet. Fills the card area so the
/// sheet card keeps its frame between loading and ready.
struct GameplayLoadingCard: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        VStack(spacing: 12) {
            // The outer sheet-card accessibility container flattens a nested
            // `.contain` group, so the loading-card id rides its primary text.
            Text("Getting the chart ready…")
                .font(ToyboxType.rubik(19, weight: .extraBold))
                .foregroundStyle(theme.ink)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Getting the chart ready…")
                .accessibilityIdentifier("gameplayLoadingCard")
            GameplayLoadingBar()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }
}

/// Static loading track from the States board: 260 × 18, 2.5 outline with a
/// grape segment from 22% to 60%. Deliberately not `ToyboxProgressBar`, which
/// is determinate-only and would announce a fake percentage.
private struct GameplayLoadingBar: View {
    static let width: CGFloat = 260
    static let height: CGFloat = 18
    static let outlineWidth: CGFloat = 2.5
    static let segmentStartFraction: CGFloat = 0.22
    static let segmentEndFraction: CGFloat = 0.60

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let shape = Capsule(style: .circular)
        let segmentWidth = Self.width * (Self.segmentEndFraction - Self.segmentStartFraction)
        ZStack(alignment: .leading) {
            shape.fill(theme.card)
            Rectangle()
                .fill(theme.progress)
                .frame(width: segmentWidth, height: Self.height)
                .offset(x: Self.width * Self.segmentStartFraction)
        }
        .frame(width: Self.width, height: Self.height)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(theme.outline, lineWidth: Self.outlineWidth)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading chart")
    }
}

/// Inline MIDI alert above the sheet card. Offers Resume only when a disconnect
/// interrupted an active run.
struct GameplayMIDIAlertBar: View {
    let message: String
    let offersResume: Bool
    let onResume: () -> Void

    var body: some View {
        ToyboxAlertBar(
            title: offersResume ? "MIDI kit disconnected." : "MIDI device needed.",
            message: message,
            actionLabel: offersResume ? "Resume" : nil,
            onAction: offersResume ? onResume : nil
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("gameplayMIDIAlertBar")
    }
}

/// Inline background-music alert above the sheet card.
struct GameplayBGMAlertBar: View {
    let errorMessage: String
    let onDismiss: () -> Void

    var body: some View {
        ToyboxAlertBar(
            title: "Background music unavailable.",
            message: errorMessage + " Playing with the metronome only.",
            actionLabel: "Dismiss",
            onAction: onDismiss
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("gameplayBGMAlertBar")
    }
}
