// Virgo/components/Toybox/ToyboxStatTile.swift
import SwiftUI

/// Surface style for `ToyboxStatTile`.
enum ToyboxStatTileSurface: Equatable {
    /// Gameplay header tiles sitting directly on the ground.
    case card
    /// Tiles nested inside a results card.
    case neutral
}

/// Toybox flat stat tile: NO outline, NO shadow — a leading-aligned
/// uppercase label over a large tabular value.
struct ToyboxStatTile: View {
    @Environment(\.colorScheme) private var colorScheme

    private let label: String
    private let value: String
    private let surface: ToyboxStatTileSurface
    private let minWidth: CGFloat

    init(
        label: String,
        value: String,
        surface: ToyboxStatTileSurface = .card,
        minWidth: CGFloat = 92
    ) {
        self.label = label
        self.value = value
        self.surface = surface
        self.minWidth = minWidth
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .toyboxUppercaseLabel(ToyboxType.statLabel, tracking: ToyboxType.statLabelTracking)
                .foregroundStyle(theme.mutedText)
                .lineLimit(1)
            Text(value)
                .font(ToyboxType.rubik(22, weight: .black))
                .monospacedDigit()
                .foregroundStyle(theme.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        // Vertical padding + minHeight (not fixed height): the mockup 60pt
        // is the floor at default sizes, but scaled label/value text must
        // grow the tile instead of painting outside its surface.
        .padding(.vertical, 6)
        .frame(minWidth: minWidth, alignment: .leading)
        .frame(minHeight: ToyboxMetrics.statTileHeight, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: ToyboxMetrics.statTileRadius)
                .fill(fill(theme))
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(value)")
    }

    private func fill(_ theme: ToyboxTheme) -> Color {
        switch surface {
        case .card: return theme.card
        case .neutral: return theme.neutralChip
        }
    }
}
