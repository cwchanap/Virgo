// Virgo/components/Toybox/ToyboxProgressBar.swift
import SwiftUI

// MARK: - Progress math

/// Pure clamping helpers for progress fractions — unit-tested on every
/// platform, no view dependencies.
enum ToyboxProgressMath {
    /// Returns `0` for NaN or values `<= 0`, `1` for values `>= 1`
    /// (including +infinity), else the value itself.
    static func clamped(_ value: Double) -> Double {
        if value.isNaN || value <= 0 { return 0 }
        if value >= 1 { return 1 }
        return value
    }

    /// Whole-percent readout of the clamped value (nearest, .toNearestOrAwayFromZero).
    static func percentage(_ value: Double) -> Int {
        Int((clamped(value) * 100).rounded())
    }
}

// MARK: - Size

/// The two mockup progress-bar sizes.
enum ToyboxProgressBarSize: Equatable {
    /// Gameplay header bar.
    case regular
    /// Server catalog row bar.
    case compact

    var height: CGFloat { self == .regular ? 22 : 16 }
    var outlineWidth: CGFloat { self == .regular ? 3 : 2.5 }
    var cornerRadius: CGFloat { self == .regular ? 11 : 8 }
}

// MARK: - Bar

/// Toybox rounded progress bar: card-filled track, a fill (grape by default)
/// scaled to the clamped value, inset ink outline. No network, no timers —
/// pure display.
struct ToyboxProgressBar: View {
    @Environment(\.colorScheme) private var colorScheme

    private let value: Double
    private let label: String
    private let size: ToyboxProgressBarSize
    private let fill: Color?
    private let minimumFill: CGFloat

    /// `minimumFill` is the narrowest fill, in points, for any value above zero.
    init(
        value: Double,
        label: String,
        size: ToyboxProgressBarSize = .regular,
        fill: Color? = nil,
        minimumFill: CGFloat = 0
    ) {
        self.value = value
        self.label = label
        self.size = size
        self.fill = fill
        self.minimumFill = minimumFill
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        // A true capsule (the corner radii equal half the track height); the
        // default `.continuous` squircle paints square tabs under strokeBorder.
        let shape = Capsule(style: .circular)
        return GeometryReader { proxy in
            let clamped = ToyboxProgressMath.clamped(value)
            let fillWidth = clamped > 0 ? max(proxy.size.width * clamped, minimumFill) : 0
            ZStack(alignment: .leading) {
                shape
                    .fill(theme.card)
                Rectangle()
                    .fill(fill ?? theme.progress)
                    .frame(width: fillWidth)
                // Partial fill only: an ink divider marks the fill's trailing
                // edge so the boundary reads exactly; 0 and 1 need no divider.
                if clamped > 0 && clamped < 1 {
                    Rectangle()
                        .fill(theme.outline)
                        .frame(width: size.outlineWidth)
                        .offset(x: fillWidth)
                }
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(theme.outline, lineWidth: size.outlineWidth)
            }
        }
        .frame(height: size.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(ToyboxProgressMath.percentage(value))%")
    }
}
