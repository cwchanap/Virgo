import SwiftUI

// MARK: - Ring size

/// `ToyboxDrumRing` variants: the song-card ring (optional preview badge),
/// the large song-sheet header ring (VIRGO-39, optional preview badge), the
/// compact summary ring, and the 48/30 row ring inside 68pt selectable rows
/// (`toybox-09-scores.html`). Any size may carry a preview badge.
enum ToyboxDrumRingSize: Equatable, Sendable {
    case regular
    case large
    case compact
    case row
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
    /// Set on the preview button itself; from outside it would land on the
    /// wrapper around it.
    var accessibilityIdentifier: String?
    let action: () -> Void
}

// MARK: - Preview badge

/// The circular badge overlaid bottom-trailing on a preview
/// `ToyboxDrumRing`: an outlined circle whose fill/symbol/opacity encode the
/// preview state (`toybox-01-foundations.html`, `toybox-03-songs.html`).
/// The regular 31pt badge rides the 84pt ring; the large song-sheet header
/// ring draws a 38pt badge so it stays legible next to its 104pt rim.
struct ToyboxPreviewBadge: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.toyboxParentFadesDisabledControls) private var parentFadesDisabledControls

    /// Scales the symbol with the diameter so it stays centred and legible
    /// at any size (14pt in the regular 31pt badge).
    private static let symbolScale: CGFloat = 14 / 31

    private let state: ToyboxPreviewState
    private let diameter: CGFloat

    init(state: ToyboxPreviewState, diameter: CGFloat = ToyboxMetrics.previewBadgeDiameter) {
        self.state = state
        self.diameter = diameter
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
                .font(.system(size: diameter * Self.symbolScale, weight: .bold))
        }
        .frame(width: diameter, height: diameter)
        .foregroundStyle(foreground)
        .overlay(
            Circle().strokeBorder(theme.outline, lineWidth: ToyboxMetrics.previewBadgeOutlineWidth)
        )
        .opacity(state == .disabled && !parentFadesDisabledControls ? 0.5 : 1)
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

    /// The badge diameter each ring size passes to `ToyboxPreviewBadge`.
    static func previewBadgeDiameter(for size: ToyboxDrumRingSize) -> CGFloat {
        switch size {
        case .large: ToyboxMetrics.previewBadgeLargeDiameter
        case .compact: ToyboxMetrics.previewBadgeCompactDiameter
        case .regular, .row: ToyboxMetrics.previewBadgeDiameter
        }
    }

    private let bpmText: String
    private let tint: ToyboxCandy
    private let size: ToyboxDrumRingSize
    private let preview: ToyboxPreviewAction?
    /// Non-nil only for the decorative Start-screen variant, whose diameter is
    /// caller-chosen (the BPM sizes stay fixed to the mockup metrics).
    private let decorativeDiameter: CGFloat?

    /// Plain ring — never interactive (no preview affordance).
    init(bpm: Int, tint: ToyboxCandy, size: ToyboxDrumRingSize = .regular) {
        self.bpmText = String(bpm)
        self.tint = tint
        self.size = size
        self.preview = nil
        self.decorativeDiameter = nil
    }

    /// Plain ring with a caller-formatted BPM label — lets gameplay display
    /// fractional/out-of-range chart tempos without trapping in an Int conversion.
    init(bpmText: String, tint: ToyboxCandy, size: ToyboxDrumRingSize = .regular) {
        self.bpmText = bpmText
        self.tint = tint
        self.size = size
        self.preview = nil
        self.decorativeDiameter = nil
    }

    /// Ring with the bottom-trailing preview badge. ONE native Button
    /// wraps ring + badge (no nested controls), and any size may carry a
    /// preview: the hit region is the ring's own box plus the badge overhang
    /// at every size. Production uses regular (song cards) and large (song
    /// sheet header, VIRGO-39).
    init(
        bpm: Int,
        tint: ToyboxCandy,
        size: ToyboxDrumRingSize = .regular,
        preview: ToyboxPreviewAction
    ) {
        self.init(bpmText: String(bpm), tint: tint, size: size, preview: preview)
    }

    /// The preview ring with a caller-formatted BPM label, like the plain ring.
    init(
        bpmText: String,
        tint: ToyboxCandy,
        size: ToyboxDrumRingSize = .regular,
        preview: ToyboxPreviewAction
    ) {
        self.bpmText = bpmText
        self.tint = tint
        self.size = size
        self.preview = preview
        self.decorativeDiameter = nil
    }

    /// Decorative ring for the Start screen: same candy-rim/white-head drawing
    /// at a caller-chosen diameter, with a dark center dot instead of BPM,
    /// 4pt outlines and an 8pt hard shadow. Purely decorative — hidden from
    /// accessibility and excluded from hit testing.
    init(tint: ToyboxCandy, decorativeDiameter: CGFloat) {
        self.bpmText = ""
        self.tint = tint
        self.size = .regular
        self.preview = nil
        self.decorativeDiameter = decorativeDiameter
    }

    @ViewBuilder
    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let ring = drumRing(theme: theme)
        if let preview {
            // macOS washes out a disabled .plain button's ENTIRE label, so the
            // tappable label stays a clear rectangle and the candy rim renders
            // as a crisp sibling at full color in every preview state. The
            // badge dims itself from its own state; the Button keeps native
            // disabled (inert) semantics and the single preview label.
            let isDisabled = preview.state == .disabled
            // Top-leading anchor: the Button's hit region extends past the
            // ring's bottom-trailing edge to cover the badge overhang, so the
            // layout box is honestly `outer + 6` square at every size
            // (90×90 regular, 110×110 large, 62×62 compact) while the ring
            // itself stays put at the origin.
            let outer = outerDiameter(of: size)
            ZStack(alignment: .topLeading) {
                ring
                    .accessibilityHidden(true)
                Button(action: preview.action) {
                    Color.clear
                        .frame(width: outer, height: outer)
                        .padding(.trailing, Self.badgeOffset)
                        .padding(.bottom, Self.badgeOffset)
                        // Rectangular hit region — circular artwork alone leaves
                        // the 84×84 square's corners untappable, and the badge
                        // overhang must stay tappable even though the badge
                        // itself excludes hit testing below.
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isDisabled)
                .accessibilityLabel(preview.accessibilityLabel)
                .toyboxAccessibilityIdentifier(preview.accessibilityIdentifier)
                // The ring is hidden from accessibility, so the button value
                // is the only place the BPM survives in every preview state.
                .accessibilityValue("\(bpmText) BPM")
                #if os(macOS)
                    .help(preview.accessibilityLabel)
                #endif
            }
            .overlay(alignment: .bottomTrailing) {
                // No offset: the layout box already ends where the badge's
                // bottom-trailing corner lands (ring outer + 6pt overhang).
                ToyboxPreviewBadge(
                    state: preview.state,
                    diameter: Self.previewBadgeDiameter(for: size)
                )
                    // Decorative only — the opaque badge must never intercept
                    // pointer clicks aimed at the preview Button underneath.
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        } else if decorativeDiameter != nil {
            ring
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        } else {
            ring
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(bpmText) BPM")
        }
    }

    @ViewBuilder
    private func drumRing(theme: ToyboxTheme) -> some View {
        if let decorativeDiameter {
            decorativeRing(theme: theme, diameter: decorativeDiameter)
        } else {
            bpmRing(theme: theme)
        }
    }

    /// The ring's own outer diameter per size — the one source for both the
    /// drawing (`bpmRing`) and the preview hit box, so the two cannot drift.
    private func outerDiameter(of size: ToyboxDrumRingSize) -> CGFloat {
        switch size {
        case .regular: ToyboxMetrics.drumRingOuter
        case .large: ToyboxMetrics.drumRingLargeOuter
        case .compact: ToyboxMetrics.drumRingCompactOuter
        case .row: ToyboxMetrics.drumRingRowOuter
        }
    }

    private func bpmRing(theme: ToyboxTheme) -> some View {
        let outer = outerDiameter(of: size)
        let inner: CGFloat
        let bpmFont: ToyboxFontSpec
        switch size {
        case .regular:
            inner = ToyboxMetrics.drumRingInner
            bpmFont = ToyboxType.rubik(18, weight: .extraBold)
        case .large:
            inner = ToyboxMetrics.drumRingLargeInner
            bpmFont = ToyboxType.rubik(23, weight: .extraBold)
        case .compact:
            inner = ToyboxMetrics.drumRingCompactInner
            bpmFont = ToyboxType.rubik(12, weight: .extraBold)
        case .row:
            inner = ToyboxMetrics.drumRingRowInner
            bpmFont = ToyboxType.rubik(11, weight: .extraBold)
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
            Text(bpmText)
                .font(bpmFont)
                .monospacedDigit()
                .foregroundStyle(theme.textOnCandy)
                // Bound to the drum-head interior (inner diameter minus the
                // 3pt inset stroke on both sides): scaled BPM text shrinks
                // to one line instead of wrapping/overflowing the rim.
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: inner - 2 * ToyboxMetrics.outlineWidth)
        }
        .frame(width: outer, height: outer)
    }

    /// Decorative Start-screen drawing: candy rim, white head at 62% diameter,
    /// dark dot at 16% instead of BPM, 4pt outlines, 8pt hard shadow painted
    /// bottom-trailing behind the rim (layout size stays the ring diameter).
    private func decorativeRing(theme: ToyboxTheme, diameter: CGFloat) -> some View {
        let outlineWidth: CGFloat = 4
        return ZStack {
            Circle()
                .fill(theme.shadow)
                .frame(width: diameter, height: diameter)
                .offset(x: ToyboxMetrics.confirmShadow, y: ToyboxMetrics.confirmShadow)
            Circle()
                .fill(tint.color)
                .overlay(Circle().strokeBorder(theme.outline, lineWidth: outlineWidth))
            Circle()
                // Drum head stays white in BOTH color schemes.
                .fill(Color(hex: 0xFFFFFF))
                .overlay(Circle().strokeBorder(theme.outline, lineWidth: outlineWidth))
                .frame(width: diameter * 0.62, height: diameter * 0.62)
            Circle()
                .fill(theme.textOnCandy)
                .frame(width: diameter * 0.16, height: diameter * 0.16)
        }
        .frame(width: diameter, height: diameter)
    }
}
