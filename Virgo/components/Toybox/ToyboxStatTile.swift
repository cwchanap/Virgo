// Virgo/components/Toybox/ToyboxStatTile.swift
import SwiftUI

/// Surface style for `ToyboxStatTile`.
enum ToyboxStatTileSurface: Equatable {
    /// Gameplay header tiles sitting directly on the ground.
    case card
    /// Tiles nested inside a results card.
    case neutral
}

/// `regular` hugs its text; `large` (session results) fills the space it gets.
enum ToyboxStatTileSize: Equatable {
    case regular
    case large

    var labelFont: ToyboxFontSpec { self == .regular ? ToyboxType.statLabel : ToyboxType.rubik(11, weight: .extraBold) }
    var valueFont: ToyboxFontSpec { ToyboxType.rubik(self == .regular ? 22 : 34, weight: .black) }
    var padding: CGFloat { self == .regular ? 14 : 20 }
    var minHeight: CGFloat { self == .regular ? ToyboxMetrics.statTileHeight : 84 }
    var cornerRadius: CGFloat { self == .regular ? ToyboxMetrics.statTileRadius : ToyboxMetrics.smallCardRadius }
}

/// Toybox flat stat tile: NO outline, NO shadow — a leading-aligned
/// uppercase label over a large tabular value.
struct ToyboxStatTile: View {
    @Environment(\.colorScheme) private var colorScheme

    private let label: String
    private let value: String
    private let surface: ToyboxStatTileSurface
    private let size: ToyboxStatTileSize
    private let minWidth: CGFloat
    private let reservedWidth: CGFloat?

    init(
        label: String,
        value: String,
        surface: ToyboxStatTileSurface = .card,
        size: ToyboxStatTileSize = .regular,
        minWidth: CGFloat = 92,
        reservedWidth: CGFloat? = nil
    ) {
        self.label = label
        self.value = value
        self.surface = surface
        self.size = size
        self.minWidth = minWidth
        self.reservedWidth = reservedWidth
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        widthConstrained(
            VStack(alignment: .leading, spacing: 4) {
                Text(label)
                    .toyboxUppercaseLabel(size.labelFont, tracking: ToyboxType.statLabelTracking)
                    .foregroundStyle(theme.mutedText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(value)
                    .font(size.valueFont)
                    .monospacedDigit()
                    .foregroundStyle(theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .padding(.horizontal, size.padding)
            // Vertical padding + minHeight (not fixed height): the mockup 60pt
            // is the floor at default sizes, but scaled label/value text must
            // grow the tile instead of painting outside its surface.
            .padding(.vertical, 6)
        )
        .frame(
            maxWidth: size == .large ? .infinity : nil,
            minHeight: size.minHeight,
            maxHeight: size == .large ? .infinity : nil,
            alignment: .leading
        )
        .background(
            RoundedRectangle(cornerRadius: size.cornerRadius)
                .fill(fill(theme))
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(value)")
    }

    @ViewBuilder
    private func widthConstrained<Content: View>(_ content: Content) -> some View {
        if let reservedWidth {
            content.frame(width: reservedWidth, alignment: .leading)
        } else {
            content.frame(minWidth: minWidth, alignment: .leading)
        }
    }

    private func fill(_ theme: ToyboxTheme) -> Color {
        switch surface {
        case .card: return theme.card
        case .neutral: return theme.neutralChip
        }
    }
}
