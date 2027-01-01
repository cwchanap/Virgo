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
        showsDetail: Binding<Bool> = .constant(false)
    ) -> some View {
        ToyboxListDetailFrame(
            selection: selection,
            showsDetail: showsDetail,
            backLabel: "Back to all songs",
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

    /// Scores-style rows: 48/30 row drum ring leading, best-score trailing.
    static func songList(select: @escaping (String) -> Void, selected: String?) -> some View {
        VStack(spacing: 10) {
            ForEach(songs) { song in
                ToyboxSelectableRow(
                    title: song.title,
                    subtitle: song.artist,
                    accessibilityLabel: "\(song.title), \(song.artist), best score \(song.bestScore)",
                    isSelected: selected == song.title,
                    onActivate: { select(song.title) },
                    leading: {
                        ToyboxDrumRing(bpm: song.bpm, tint: song.tint, size: .row)
                    },
                    trailing: {
                        Text(song.bestScore)
                            .font(ToyboxType.rubik(15, weight: .extraBold))
                            .monospacedDigit()
                    }
                )
            }
        }
    }

    /// Settings-style rows: flat 44×44 candy squares + trailing chevrons
    /// (`toybox-10-settings.html`, 320pt list column).
    static let settingsSections: [SettingsSection] = [
        SettingsSection(title: "Input", subtitle: "Keyboard and MIDI", icon: "keyboard.fill", candy: .mint),
        SettingsSection(title: "Drum notation", subtitle: "Note positions", icon: "music.note", candy: .pink),
        SettingsSection(title: "Appearance", subtitle: "Light or dark", icon: "circle.lefthalf.filled", candy: .sun)
    ]

    struct SettingsSection: Identifiable {
        let title: String
        let subtitle: String
        let icon: String
        let candy: ToyboxCandy

        var id: String { title }
    }

    static func settingsList(select: @escaping (String) -> Void, selected: String?) -> some View {
        VStack(spacing: 10) {
            ForEach(settingsSections) { section in
                settingsRow(for: section, isSelected: selected == section.title, onActivate: { select(section.title) })
            }
        }
    }

    /// Settings row piece: flat 44×44 candy square (radius 14, NO outline,
    /// dark ink icon) + trailing chevron — `toybox-10-settings.html`.
    static func settingsRow(
        for section: SettingsSection,
        isSelected: Bool,
        onActivate: @escaping () -> Void
    ) -> some View {
        ToyboxSelectableRow(
            title: section.title,
            subtitle: section.subtitle,
            isSelected: isSelected,
            onActivate: onActivate,
            leading: { SettingsRowIcon(icon: section.icon, candy: section.candy) },
            trailing: {
                Image(systemName: "chevron.right")
            }
        )
    }

    /// The Settings list/detail variant: a 320pt list column per the mockup.
    static func settingsFrame(
        selection: Binding<String?>,
        showsDetail: Binding<Bool> = .constant(false)
    ) -> some View {
        ToyboxListDetailFrame(
            selection: selection,
            showsDetail: showsDetail,
            listWidth: 320,
            backLabel: "Back to settings",
            list: { select in
                settingsList(select: select, selected: selection.wrappedValue)
            },
            detail: { title in
                settingsDetail(for: title)
            },
            emptyDetail: {
                emptyDetail
            }
        )
    }

    static func settingsDetail(for title: String) -> some View {
        FixtureSlabText(title: title, subtitle: "Section settings", a11yLabel: "\(title) settings")
    }

    static func detailCard(for title: String) -> some View {
        let song = songs.first { $0.title == title }
        return FixtureSlabText(
            title: title,
            subtitle: song?.artist ?? "Unknown artist",
            a11yLabel: "\(title) detail"
        ) {
            HStack(alignment: .top, spacing: 14) {
                ToyboxStatTile(label: "Best score", value: song?.bestScore ?? "—")
                ToyboxStatTile(label: "BPM", value: song.map { String($0.bpm) } ?? "—")
                ToyboxStatTile(label: "Combo", value: "212×", surface: .neutral)
            }
            ToyboxProgressBar(value: 0.45, label: "Song progress")
        }
    }

    static var emptyDetail: some View {
        FixtureSlabText(title: "Pick a song", subtitle: nil, a11yLabel: "Pick a song")
    }
}

/// Theme-resolving slab text used by the fixture's detail/empty content:
/// `.toyboxSurface()` is background-only, so detail text carries its own
/// explicit ink/muted roles.
private struct FixtureSlabText<Extras: View>: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let subtitle: String?
    let a11yLabel: String
    @ViewBuilder var extras: () -> Extras

    init(
        title: String,
        subtitle: String?,
        a11yLabel: String,
        @ViewBuilder extras: @escaping () -> Extras = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle
        self.a11yLabel = a11yLabel
        self.extras = extras
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(ToyboxType.rubik(subtitle == nil ? 15 : 24, weight: subtitle == nil ? .extraBold : .black))
                .foregroundStyle(theme.ink)
            if let subtitle {
                Text(subtitle)
                    .font(ToyboxType.rubik(13, weight: .medium))
                    .foregroundStyle(theme.mutedText)
            }
            extras()
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .toyboxSlab()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(a11yLabel)
    }
}

/// The flat 44×44 candy square leading a Settings row: radius 14, NO outline,
/// dark ink icon — `toybox-10-settings.html`.
private struct SettingsRowIcon: View {
    @Environment(\.colorScheme) private var colorScheme

    let icon: String
    let candy: ToyboxCandy

    var body: some View {
        RoundedRectangle(cornerRadius: 14)
            .fill(candy.color)
            .frame(width: 44, height: 44)
            .overlay {
                Image(systemName: icon)
                    .font(ToyboxType.button)
                    .foregroundStyle(ToyboxTheme.resolve(colorScheme).textOnCandy)
            }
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
                    accessibilityLabel: "Thunder Beat, Rock Masters, best score 128,450",
                    isSelected: true,
                    onActivate: {},
                    leading: { ToyboxDrumRing(bpm: 140, tint: .tomato, size: .row) },
                    trailing: {
                        Text("128,450")
                            .font(ToyboxType.rubik(15, weight: .extraBold))
                            .monospacedDigit()
                    }
                )
                ToyboxSelectableRow(
                    title: "Neon Groove",
                    subtitle: "Synth Kids",
                    accessibilityLabel: "Neon Groove, Synth Kids, best score 94,200",
                    isSelected: false,
                    onActivate: {},
                    leading: { ToyboxDrumRing(bpm: 96, tint: .mint, size: .row) },
                    trailing: {
                        Text("94,200")
                            .font(ToyboxType.rubik(15, weight: .extraBold))
                            .monospacedDigit()
                    }
                )
                ForEach(ToyboxListDetailGalleryFixture.settingsSections) { section in
                    settingsRow(
                        for: section,
                        isSelected: section.title == "Input",
                        onActivate: {}
                    )
                }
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
                showsDetail: .constant(false)
            )
            .frame(width: 520, height: 320)
        }
    }

    private var narrowDetailSection: some View {
        sectionCard("Narrow detail — 520pt, Back preserves selection") {
            ToyboxListDetailGalleryFixture.frame(
                selection: .constant("Thunder Beat"),
                showsDetail: .constant(true)
            )
            .frame(width: 520, height: 320)
        }
    }

    // MARK: Pieces

    private func settingsRow(
        for section: ToyboxListDetailGalleryFixture.SettingsSection,
        isSelected: Bool,
        onActivate: @escaping () -> Void
    ) -> some View {
        ToyboxListDetailGalleryFixture.settingsRow(
            for: section,
            isSelected: isSelected,
            onActivate: onActivate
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
        showsDetail: .constant(true)
    )
    .padding(24)
    .frame(width: 520, height: 832)
    .toyboxSurface()
    .environment(\.colorScheme, .light)
}

#Preview("List & Detail — Narrow detail 520 Dark") {
    ToyboxListDetailGalleryFixture.frame(
        selection: .constant("Thunder Beat"),
        showsDetail: .constant(true)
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
