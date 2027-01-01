// Virgo/components/Toybox/ToyboxSticker.swift
import SwiftUI

// MARK: - Sticker

/// Decorative outlined sticker family from the mockups. Every sticker goes
/// through `.toyboxSlab(...)` so border/shadow geometry is never duplicated.
///
/// Tilt rule: ONLY decorative stickers tilt (1°–3°) — controls never tilt,
/// and the combo-break state is deliberately flat (0° tilt, no shadow) to
/// read as "dead" per the reference.
struct ToyboxSticker: View {
    @Environment(\.colorScheme) private var colorScheme

    private enum Kind: Equatable {
        case virgoRegular
        case virgoCompact
        case virgoHero(scale: CGFloat)
        case celebration(String)
        case bestScore(value: String, compact: Bool)
        case combo(count: Int, isBroken: Bool)
    }

    private struct Spec {
        let height: CGFloat
        let horizontalPadding: CGFloat
        let cornerRadius: CGFloat
        let shadowOffset: CGFloat
        let rotationDegrees: Double
        /// Configurable per variant; the hero wordmark uses a heavier 6pt outline.
        var outlineWidth: CGFloat = ToyboxMetrics.outlineWidth
    }

    private let kind: Kind

    private init(kind: Kind) {
        self.kind = kind
    }

    // MARK: Constructors

    /// Wordmark sticker; `compact` fits narrow headers.
    static func virgo(compact: Bool = false) -> ToyboxSticker {
        .init(kind: compact ? .virgoCompact : .virgoRegular)
    }

    /// Oversized Start-screen wordmark. `scale` sizes the whole spec in
    /// LAYOUT (156pt type, 200pt height, 56pt padding, radius 52, 6pt outline,
    /// 14pt shadow at scale 1) so smaller windows shrink the sticker itself —
    /// never a drawing-only `scaleEffect`, which would clip or overlap at
    /// narrow widths and large Dynamic Type sizes. Text still scales with
    /// Dynamic Type through `ToyboxType`, growing the slab past the minimum
    /// height instead of clipping.
    static func virgoHero(scale: CGFloat = 1) -> ToyboxSticker {
        .init(kind: .virgoHero(scale: scale))
    }

    /// e.g. "NEW HIGH SCORE!" — grape slab tilted +3°.
    static func celebration(_ text: String) -> ToyboxSticker {
        .init(kind: .celebration(text))
    }

    /// A trophy and the value, e.g. "128,450" — sun slab tilted -1.5°. VoiceOver
    /// reads "Best score 128,450". `compact` fits beside a header's controls.
    static func bestScore(value: String, compact: Bool = false) -> ToyboxSticker {
        .init(kind: .bestScore(value: value, compact: compact))
    }

    /// Active combo tilts -3° with a shadow; the break state is flat (0°, none).
    static func combo(count: Int, isBroken: Bool = false) -> ToyboxSticker {
        .init(kind: .combo(count: count, isBroken: isBroken))
    }

    // MARK: Body

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let spec = Self.spec(of: kind)
        content
            .foregroundStyle(Self.foreground(of: kind, theme: theme))
            .padding(.horizontal, spec.horizontalPadding)
            // minHeight, not fixed height: spec height at default sizes,
            // growing with scaled text instead of clipping it.
            .padding(.vertical, 6)
            .frame(minHeight: spec.height)
            .toyboxSlab(
                fill: Self.fill(of: kind, theme: theme),
                outlineWidth: spec.outlineWidth,
                cornerRadius: spec.cornerRadius,
                shadowOffset: spec.shadowOffset
            )
            .rotationEffect(.degrees(spec.rotationDegrees))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.accessibilityLabel(of: kind))
    }

    @ViewBuilder
    private var content: some View {
        switch kind {
        case .virgoRegular:
            Text("VIRGO")
                .font(ToyboxType.rubik(24, weight: .black))
                .tracking(0.48)
        case .virgoCompact:
            Text("VIRGO")
                .font(ToyboxType.rubik(20, weight: .black))
                .tracking(0.40)
        case .virgoHero(let scale):
            Text("VIRGO")
                .font(ToyboxType.rubik(156 * scale, weight: .black))
                .tracking(3.12 * scale)
        case .celebration(let text):
            Text(text)
                .font(ToyboxType.rubik(22, weight: .black))
                .tracking(0.44)
        case .bestScore(let value, let compact):
            HStack(spacing: compact ? 10 : 14) {
                Image(systemName: "trophy.fill")
                    .font(ToyboxType.rubik(compact ? 18 : 22, weight: .black))
                Text(value)
                    .font(ToyboxType.rubik(compact ? 24 : 30, weight: .black))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            }
        case .combo(let count, let isBroken):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(count)×")
                    .font(ToyboxType.rubik(34, weight: .black))
                    .monospacedDigit()
                Text(isBroken ? "Combo break" : "Combo")
                    .toyboxUppercaseLabel(ToyboxType.rubik(11, weight: .extraBold), tracking: 0.77)
            }
        }
    }

    // MARK: Per-variant resolution

    private static func spec(of kind: Kind) -> Spec {
        switch kind {
        case .virgoRegular:
            return Spec(
                height: ToyboxMetrics.virgoStickerHeight,
                horizontalPadding: 18,
                cornerRadius: 16,
                shadowOffset: ToyboxMetrics.smallShadow,
                rotationDegrees: -3
            )
        case .virgoCompact:
            return Spec(
                height: 44,
                horizontalPadding: 15,
                cornerRadius: 16,
                shadowOffset: ToyboxMetrics.smallShadow,
                rotationDegrees: -3
            )
        case .virgoHero(let scale):
            return Self.heroSpec(scale: scale)
        case .celebration:
            return Spec(
                height: 56,
                horizontalPadding: 19,
                cornerRadius: 16,
                shadowOffset: ToyboxMetrics.smallShadow,
                rotationDegrees: 3
            )
        case .bestScore(_, let compact):
            return Spec(
                height: compact ? 52 : 64,
                horizontalPadding: compact ? 14 : 18,
                cornerRadius: 20,
                shadowOffset: ToyboxMetrics.smallShadow,
                rotationDegrees: -1.5
            )
        case .combo(_, let isBroken):
            return Spec(
                height: 68,
                horizontalPadding: 16,
                cornerRadius: 20,
                // Combo break: 0° tilt and NO shadow per the reference.
                shadowOffset: isBroken ? ToyboxMetrics.noShadow : ToyboxMetrics.smallShadow,
                rotationDegrees: isBroken ? 0 : -3
            )
        }
    }

    /// The hero spec at reference size (200 high, 56 padding, radius 52,
    /// 14pt shadow, 6pt outline, −3°), uniformly scaled for smaller windows.
    private static func heroSpec(scale: CGFloat) -> Spec {
        Spec(
            height: 200 * scale,
            horizontalPadding: 56 * scale,
            cornerRadius: 52 * scale,
            shadowOffset: 14 * scale,
            rotationDegrees: -3,
            outlineWidth: 6 * scale
        )
    }

    private static func fill(of kind: Kind, theme: ToyboxTheme) -> Color {
        switch kind {
        case .virgoRegular, .virgoCompact, .virgoHero, .bestScore:
            return ToyboxCandy.sun.color
        case .celebration, .combo(_, false):
            return theme.progress
        case .combo(_, true):
            return theme.card
        }
    }

    private static func foreground(of kind: Kind, theme: ToyboxTheme) -> Color {
        switch kind {
        case .combo(_, true):
            return theme.ink
        case .virgoRegular, .virgoCompact, .virgoHero, .celebration, .bestScore, .combo(_, false):
            return theme.textOnCandy
        }
    }

    private static func accessibilityLabel(of kind: Kind) -> String {
        switch kind {
        case .virgoRegular, .virgoCompact, .virgoHero:
            return "VIRGO"
        case .celebration(let text):
            return text
        case .bestScore(let value, _):
            return "Best score \(value)"
        case .combo(let count, let isBroken):
            return isBroken ? "\(count)× Combo break" : "\(count)× Combo"
        }
    }
}

// MARK: - Judgment badge

/// Toybox flat judgment badge driven strictly by the gameplay
/// `TimingAccuracy` (no duplicate judgment enum): candy fill, NO outline,
/// NO shadow, and the label always visible so color is never the sole cue.
struct ToyboxJudgmentBadge: View {
    @Environment(\.colorScheme) private var colorScheme

    private let accuracy: TimingAccuracy
    private let detail: String?

    init(accuracy: TimingAccuracy, detail: String? = nil) {
        self.accuracy = accuracy
        self.detail = detail
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        HStack(spacing: 8) {
            Text(accuracy.toyboxLabel)
                .font(ToyboxType.rubik(17, weight: .black))
            if let detail {
                Text(detail)
                    .font(ToyboxType.rubik(13, weight: .bold))
                    .monospacedDigit()
            }
        }
        .foregroundStyle(theme.textOnCandy)
        .padding(.horizontal, 16)
        // minHeight, not fixed height: 44pt at default sizes, growing with
        // scaled text instead of clipping it.
        .padding(.vertical, 6)
        .frame(minHeight: 44)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(accuracy.toyboxColor)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(badgeAccessibilityLabel)
    }

    private var badgeAccessibilityLabel: String {
        guard let detail else { return accuracy.toyboxLabel }
        return "\(accuracy.toyboxLabel) \(detail)"
    }
}
