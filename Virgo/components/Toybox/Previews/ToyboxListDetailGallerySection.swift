#if DEBUG
import SwiftUI

// MARK: - Shared fixture

/// One deterministic list/detail fixture shared by this gallery section, its
/// previews, and `ToyboxListDetailTests` hosted renders/presses — so gallery
/// pixels and test pixels always come from the same content.
enum ToyboxListDetailGalleryFixture {
    struct Song: Identifiable {
        let title: String
        let artist: String
        let bpm: Int
        let tint: ToyboxCandy
        let bestScore: String

        var id: String { title }
    }

    static let songs: [Song] = [
        Song(title: "Thunder Beat", artist: "Rock Masters", bpm: 140, tint: .tomato, bestScore: "128,450"),
        Song(title: "Neon Groove", artist: "Synth Kids", bpm: 96, tint: .mint, bestScore: "94,200"),
        Song(title: "Midnight Pulse", artist: "Night Owls", bpm: 172, tint: .sky, bestScore: "76,030")
    ]

    /// The full frame wired to the song list, detail card and empty prompt.
    static func frame(
        selection: Binding<String?>,
        initialShowsDetail: Bool = false
    ) -> some View {
        ToyboxListDetailFrame(
            selection: selection,
            backLabel: "Back to all songs",
            initialShowsDetail: initialShowsDetail,
            list: { select in
                songList(select: select, selected: selection.wrappedValue)
            },
            detail: { title in
                detailCard(for: title)
            },
            emptyDetail: {
                emptyDetail
            }
        )
    }

    /// Scores-style rows: compact drum ring leading, best-score trailing.
    static func songList(select: @escaping (String) -> Void, selected: String?) -> some View {
        VStack(spacing: 10) {
            ForEach(songs) { song in
                ToyboxSelectableRow(
                    title: song.title,
                    subtitle: song.artist,
                    isSelected: selected == song.title,
                    onActivate: { select(song.title) },
                    leading: {
                        ToyboxDrumRing(bpm: song.bpm, tint: song.tint, size: .compact)
                    },
                    trailing: {
                        Text(song.bestScore)
                            .font(ToyboxType.rubik(13, weight: .bold))
                    }
                )
            }
        }
    }

    static func detailCard(for title: String) -> some View {
        let song = songs.first { $0.title == title }
        return VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(ToyboxType.rubik(24, weight: .black))
            Text(song?.artist ?? "Unknown artist")
                .font(ToyboxType.rubik(13, weight: .medium))
            HStack(alignment: .top, spacing: 14) {
                ToyboxStatTile(label: "Best score", value: song?.bestScore ?? "—")
                ToyboxStatTile(label: "BPM", value: song.map { String($0.bpm) } ?? "—")
                ToyboxStatTile(label: "Combo", value: "212×", surface: .neutral)
            }
            ToyboxProgressBar(value: 0.45, label: "Song progress")
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .toyboxSlab()
    }

    static var emptyDetail: some View {
        Text("Pick a song")
            .font(ToyboxType.rubik(15, weight: .extraBold))
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .toyboxSlab()
    }
}

// MARK: - Gallery section

/// Task 8 shared-family gallery section: selectable rows (Scores + Settings
/// styles), the wide split board, and both narrow states rendered from the
/// same fixture. Rendered by `ToyboxGallery` and rasterized by
/// `ToyboxListDetailTests`. Deterministic: fixed strings, no-op actions.
struct ToyboxListDetailGallerySection: View {
    @Environment(\.colorScheme) private var colorScheme

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: ToyboxMetrics.defaultColumnSpacing) {
            rowsSection
            splitSection
            narrowListSection
            narrowDetailSection
        }
    }

    // MARK: Sections

    private var rowsSection: some View {
        sectionCard("Selectable rows — selected vs unselected") {
            VStack(spacing: 12) {
                ToyboxSelectableRow(
                    title: "Thunder Beat",
                    subtitle: "Rock Masters",
                    isSelected: true,
                    onActivate: {},
                    leading: { ToyboxDrumRing(bpm: 140, tint: .tomato, size: .compact) },
                    trailing: { Text("128,450").font(ToyboxType.rubik(13, weight: .bold)) }
                )
                ToyboxSelectableRow(
                    title: "Neon Groove",
                    subtitle: "Synth Kids",
                    isSelected: false,
                    onActivate: {},
                    leading: { ToyboxDrumRing(bpm: 96, tint: .mint, size: .compact) },
                    trailing: { Text("94,200").font(ToyboxType.rubik(13, weight: .bold)) }
                )
                settingsRow(title: "MIDI input", subtitle: "Learn a kit", icon: "waveform", isSelected: false)
                settingsRow(title: "Metronome", subtitle: "Click and accents", icon: "metronome", isSelected: true)
            }
        }
    }

    private var splitSection: some View {
        sectionCard("Split board — wide canvas (1280pt reference)") {
            // Explicit 1280pt width in a horizontal scroll: the board is
            // ALWAYS in .split mode, regardless of the section's container width.
            ScrollView(.horizontal) {
                ToyboxListDetailGalleryFixture.frame(selection: .constant("Thunder Beat"))
                    .frame(width: 1280, height: 320)
            }
        }
    }

    private var narrowListSection: some View {
        sectionCard("Narrow list — 520pt, selection alone never pushes") {
            ToyboxListDetailGalleryFixture.frame(
                selection: .constant("Thunder Beat"),
                initialShowsDetail: false
            )
            .frame(width: 520, height: 320)
        }
    }

    private var narrowDetailSection: some View {
        sectionCard("Narrow detail — 520pt, Back preserves selection") {
            ToyboxListDetailGalleryFixture.frame(
                selection: .constant("Thunder Beat"),
                initialShowsDetail: true
            )
            .frame(width: 520, height: 320)
        }
    }

    // MARK: Pieces

    private func settingsRow(
        title: String,
        subtitle: String,
        icon: String,
        isSelected: Bool
    ) -> some View {
        ToyboxSelectableRow(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            onActivate: {},
            leading: {
                Image(systemName: icon)
                    .font(ToyboxType.button)
                    .frame(width: 48, height: 48)
                    .toyboxSlab(cornerRadius: 24, shadowOffset: ToyboxMetrics.noShadow)
            },
            trailing: {
                Image(systemName: "chevron.right")
            }
        )
    }

    private func sectionCard<Content: View>(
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

// Previews open THIS section's states directly at the spec canvas sizes
// (the gallery stays the full-catalog container — the section remains
// mounted there).
#Preview("List & Detail — Split 1280 Light") {
    ToyboxListDetailGalleryFixture.frame(selection: .constant("Thunder Beat"))
        .padding(24)
        .frame(width: 1280, height: 832)
        .toyboxSurface()
        .environment(\.colorScheme, .light)
}

#Preview("List & Detail — Split 1280 Dark") {
    ToyboxListDetailGalleryFixture.frame(selection: .constant("Thunder Beat"))
        .padding(24)
        .frame(width: 1280, height: 832)
        .toyboxSurface()
        .environment(\.colorScheme, .dark)
}

#Preview("List & Detail — Narrow list 520 Light") {
    ToyboxListDetailGalleryFixture.frame(selection: .constant("Thunder Beat"))
        .padding(24)
        .frame(width: 520, height: 832)
        .toyboxSurface()
        .environment(\.colorScheme, .light)
}

#Preview("List & Detail — Narrow list 520 Dark") {
    ToyboxListDetailGalleryFixture.frame(selection: .constant("Thunder Beat"))
        .padding(24)
        .frame(width: 520, height: 832)
        .toyboxSurface()
        .environment(\.colorScheme, .dark)
}

#Preview("List & Detail — Narrow detail 520 Light") {
    ToyboxListDetailGalleryFixture.frame(
        selection: .constant("Thunder Beat"),
        initialShowsDetail: true
    )
    .padding(24)
    .frame(width: 520, height: 832)
    .toyboxSurface()
    .environment(\.colorScheme, .light)
}

#Preview("List & Detail — Narrow detail 520 Dark") {
    ToyboxListDetailGalleryFixture.frame(
        selection: .constant("Thunder Beat"),
        initialShowsDetail: true
    )
    .padding(24)
    .frame(width: 520, height: 832)
    .toyboxSurface()
    .environment(\.colorScheme, .dark)
}

// Direct section previews: the selected/unselected row comparisons plus the
// always-split wide board and both narrow boards in one column.
#Preview("List + Detail Section — Light") {
    ScrollView {
        ToyboxListDetailGallerySection()
    }
    .padding(24)
    .frame(width: 1280, height: 832)
    .toyboxSurface()
    .environment(\.colorScheme, .light)
}

#Preview("List + Detail Section — Dark") {
    ScrollView {
        ToyboxListDetailGallerySection()
    }
    .padding(24)
    .frame(width: 1280, height: 832)
    .toyboxSurface()
    .environment(\.colorScheme, .dark)
}
#endif
