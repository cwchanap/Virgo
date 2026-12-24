//
//  SongRow.swift
//  Virgo
//
//  Downloaded song as a narrow row. The whole row opens the difficulty picker.
//  It has no preview control: preview at this width comes with the song sheet.
//

import SwiftUI
import SwiftData

struct SongRow: View {
    let song: Song
    let isDeleting: Bool
    let onOpen: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    @State private var availableDifficulties: [Difficulty] = []

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let tint = ToyboxSongTint.candy(for: song.serverSongId)
        Button(action: onOpen) {
            HStack(spacing: 12) {
                ToyboxDrumRing(
                    bpmText: PracticeSettingsService.roundedBPMText(song.bpm),
                    tint: tint,
                    size: .compact
                )
                // Pads beside the titles when the titles keep their ideal width.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        titles(theme: theme)
                        pads
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        titles(theme: theme)
                        pads
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(theme.ink)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(SongRowButtonStyle(tint: tint))
        .disabled(isDeleting)
        .loadSongRelationships(for: song) { data in
            availableDifficulties = data.availableDifficulties
        }
    }

    private func titles(theme: ToyboxTheme) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(song.title)
                .font(ToyboxType.rubik(17, weight: .extraBold))
                .foregroundStyle(theme.ink)
            Text("\(song.artist) · \(song.duration)")
                .font(ToyboxType.rubik(13, weight: .medium))
                .foregroundStyle(theme.mutedText)
        }
        .lineLimit(1)
        // A fixed ideal width, so a long title never decides where the pads go.
        .frame(minWidth: 0, idealWidth: 120, maxWidth: .infinity, alignment: .leading)
    }

    private var pads: some View {
        ToyboxDifficultyPads(available: Set(availableDifficulties), compact: true)
    }
}

/// The row's tinted slab, which shifts into its shadow while pressed.
private struct SongRowButtonStyle: ButtonStyle {
    let tint: ToyboxCandy

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        return configuration.label
            .padding(12)
            .toyboxSlab(
                fill: theme.paleTint(tint),
                outlineColor: theme.tintedCardOutline,
                outlineWidth: ToyboxMetrics.outlineWidth,
                cornerRadius: ToyboxMetrics.smallCardRadius,
                shadowOffset: ToyboxMetrics.smallShadow,
                isPressed: configuration.isPressed && isEnabled
            )
            .contentShape(RoundedRectangle(cornerRadius: ToyboxMetrics.smallCardRadius))
            .opacity(isEnabled ? 1 : 0.45)
    }
}
