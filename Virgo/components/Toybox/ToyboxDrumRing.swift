import SwiftUI

// MARK: - Ring size

/// `ToyboxDrumRing` variants: the song-card ring (optional preview badge) and
/// the compact summary ring — which is always noninteractive.
enum ToyboxDrumRingSize: Equatable, Sendable {
    case regular
    case compact
}

// MARK: - Preview state & action

/// Preview playback state driving the badge's fill, symbol and muting.
enum ToyboxPreviewState: Equatable, Sendable {
    case idle
    case playing
    case disabled
}

/// Value-only preview affordance handed to `ToyboxDrumRing`: the caller owns
/// the audio toggle; the ring only paints state and fires `action`. No audio
/// ever lives inside the ring itself.
struct ToyboxPreviewAction {
    let state: ToyboxPreviewState
    let accessibilityLabel: String
    let action: () -> Void
}

// MARK: - Preview badge

/// The 31pt circular badge overlaid bottom-trailing on a regular
/// `ToyboxDrumRing`: an outlined circle whose fill/symbol/opacity encode the
/// preview state (`toybox-01-foundations.html`, `toybox-03-songs.html`).
struct ToyboxPreviewBadge: View {
    @Environment(\.colorScheme) private var colorScheme

    private static let diameter: CGFloat = 31
    private static let symbolSize: CGFloat = 14

    private let state: ToyboxPreviewState

    init(state: ToyboxPreviewState) {
        self.state = state
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let fill: Color
        let foreground: Color
        let symbol: String
        switch state {
        case .idle:
            fill = theme.card
            foreground = theme.ink
            symbol = "speaker.wave.2.fill"
        case .playing:
            fill = theme.selectedFill
            foreground = theme.selectedText
            symbol = "pause.fill"
        case .disabled:
            fill = theme.card
            foreground = theme.mutedText
            symbol = "speaker.slash.fill"
        }
        return ZStack {
            Circle().fill(fill)
            Image(systemName: symbol)
                .font(.system(size: Self.symbolSize, weight: .bold))
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .foregroundStyle(foreground)
        .overlay(
            Circle().strokeBorder(theme.outline, lineWidth: ToyboxMetrics.previewBadgeOutlineWidth)
        )
        .opacity(state == .disabled ? 0.5 : 1)
    }
}

// MARK: - Drum ring

/// The Toybox drum ring: candy outer circle, white drum head carrying the BPM
/// integer in dark tabular ink, outlined in `theme.outline` in both schemes.
/// Geometry per `toybox-01-foundations.html` / `toybox-03-songs.html`.
/// Purely visual — no audio calls; callers own the preview toggle.
struct ToyboxDrumRing: View {
    @Environment(\.colorScheme) private var colorScheme

    /// Badge sticks out past the ring edge (mockup `right/bottom: -6px`).
    private static let badgeOffset: CGFloat = 6

    private let bpm: Int
    private let tint: ToyboxCandy
    private let size: ToyboxDrumRingSize
    private let preview: ToyboxPreviewAction?

    /// Plain ring — never interactive (no preview affordance).
    init(bpm: Int, tint: ToyboxCandy, size: ToyboxDrumRingSize = .regular) {
        self.bpm = bpm
        self.tint = tint
        self.size = size
        self.preview = nil
    }

    /// Regular ring with the bottom-trailing preview badge. ONE native Button
    /// wraps ring + badge (no nested controls). Compact rings cannot carry a
    /// preview because only this init accepts a `ToyboxPreviewAction`.
    init(bpm: Int, tint: ToyboxCandy, preview: ToyboxPreviewAction) {
        self.bpm = bpm
        self.tint = tint
        self.size = .regular
        self.preview = preview
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let ring = drumRing(theme: theme)
        if let preview {
            Button(action: preview.action) {
                ring
                    .overlay(alignment: .bottomTrailing) {
                        ToyboxPreviewBadge(state: preview.state)
                            .offset(x: Self.badgeOffset, y: Self.badgeOffset)
                    }
                    // Rectangular hit region INSIDE the label — circular artwork
                    // alone leaves the 84×84 square's corners untappable.
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(preview.state == .disabled)
            .accessibilityLabel(preview.accessibilityLabel)
        } else {
            ring
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(bpm) BPM")
        }
    }

    private func drumRing(theme: ToyboxTheme) -> some View {
        let outer: CGFloat
        let inner: CGFloat
        let bpmFont: Font
        switch size {
        case .regular:
            outer = ToyboxMetrics.drumRingOuter
            inner = ToyboxMetrics.drumRingInner
            bpmFont = ToyboxType.rubik(18, weight: .extraBold)
        case .compact:
            outer = ToyboxMetrics.drumRingCompactOuter
            inner = ToyboxMetrics.drumRingCompactInner
            bpmFont = ToyboxType.rubik(12, weight: .extraBold)
        }
        return ZStack {
            Circle()
                .fill(tint.color)
                .overlay(Circle().strokeBorder(theme.outline, lineWidth: ToyboxMetrics.outlineWidth))
            Circle()
                // Drum head stays white in BOTH color schemes (toybox-03-songs.html).
                .fill(Color(hex: 0xFFFFFF))
                .overlay(Circle().strokeBorder(theme.outline, lineWidth: ToyboxMetrics.outlineWidth))
                .frame(width: inner, height: inner)
            Text("\(bpm)")
                .font(bpmFont)
                .monospacedDigit()
                .foregroundStyle(theme.textOnCandy)
        }
        .frame(width: outer, height: outer)
    }
}
