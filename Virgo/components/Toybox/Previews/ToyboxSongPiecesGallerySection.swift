#if DEBUG
import SwiftUI

/// Task 6 song-pieces gallery section: drum rings in all preview states plus
/// the compact ring, summary difficulty pads, and interactive level pads.
/// Rendered by `ToyboxGallery` and rasterized by
/// `ToyboxSongPiecesTests`. Deterministic: fixed strings, no-op actions,
/// no audio.
struct ToyboxSongPiecesGallerySection: View {
    @Environment(\.colorScheme) private var colorScheme

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: ToyboxMetrics.defaultColumnSpacing) {
            drumRingsSection
            summaryPadsSection
            interactivePadsSection
            drumPicturesSection
        }
    }

    // MARK: - Drum rings

    private var drumRingsSection: some View {
        songPiecesCard("Drum rings & preview badge") {
            HStack(alignment: .center, spacing: ToyboxMetrics.defaultColumnSpacing) {
                ToyboxDrumRing(
                    bpm: 140,
                    tint: .tomato,
                    preview: ToyboxPreviewAction(
                        state: .idle,
                        accessibilityLabel: "Preview of Thunder Beat",
                        action: {}
                    )
                )
                ToyboxDrumRing(
                    bpm: 128,
                    tint: .sky,
                    preview: ToyboxPreviewAction(
                        state: .playing,
                        accessibilityLabel: "Stop preview of Electronic Pulse",
                        action: {}
                    )
                )
                ToyboxDrumRing(
                    bpm: 95,
                    tint: .pink,
                    preview: ToyboxPreviewAction(
                        state: .disabled,
                        accessibilityLabel: "Preview of Latin Rhythm",
                        action: {}
                    )
                )
                ToyboxDrumRing(
                    bpm: 112,
                    tint: .grape,
                    size: .large,
                    preview: ToyboxPreviewAction(
                        state: .idle,
                        accessibilityLabel: "Preview of Midnight Parade",
                        action: {}
                    )
                )
                ToyboxDrumRing(bpm: 120, tint: .sun, size: .compact)
            }
        }
    }

    // MARK: - Difficulty pads

    private var summaryPadsSection: some View {
        songPiecesCard("Summary pads — present H/EX only") {
            ToyboxDifficultyPads(available: [.hard, .expert])
            ToyboxDifficultyPads(available: [.easy, .medium, .hard, .expert], compact: true)
        }
    }

    private var interactivePadsSection: some View {
        songPiecesCard("Interactive pads with levels") {
            ToyboxDifficultyPads(
                available: [.easy: 30, .medium: 50, .hard: 70],
                onSelect: { _ in }
            )
        }
    }

    // MARK: - Drum pictures

    private var drumPicturesSection: some View {
        songPiecesCard("Drum pictures") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84))], spacing: 16) {
                ForEach(DrumType.allCases, id: \.self) { drum in
                    VStack(spacing: 6) {
                        ToyboxDrumPicture(drum: drum, size: 60)
                        Text(drum.displayName)
                            .font(ToyboxType.rubik(13, weight: .bold))
                            .foregroundStyle(theme.mutedText)
                    }
                }
            }
        }
    }

    // MARK: - Chrome

    private func songPiecesCard<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .toyboxUppercaseLabel(ToyboxType.label, tracking: ToyboxType.labelTracking)
                .foregroundStyle(theme.mutedText)
            content()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .toyboxSlab()
    }
}

// Previews open THIS section directly (the gallery stays the full-catalog
// container — the section remains mounted there).
#Preview("Song Pieces — Light") {
    ScrollView {
        ToyboxSongPiecesGallerySection()
            .padding(ToyboxMetrics.defaultColumnSpacing)
    }
    .toyboxSurface()
    .environment(\.colorScheme, .light)
    .frame(width: 900, height: 800)
}

#Preview("Song Pieces — Dark") {
    ScrollView {
        ToyboxSongPiecesGallerySection()
            .padding(ToyboxMetrics.defaultColumnSpacing)
    }
    .toyboxSurface()
    .environment(\.colorScheme, .dark)
    .frame(width: 900, height: 800)
}
#endif
