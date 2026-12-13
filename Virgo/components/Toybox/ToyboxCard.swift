// Virgo/components/Toybox/ToyboxCard.swift
import SwiftUI

/// Composable Toybox card container: content padded inside a `.toyboxSlab(...)`
/// with the card defaults from the foundations mockup. Never duplicates slab
/// geometry — every outline/shadow pixel is owned by `.toyboxSlab(...)`.
struct ToyboxCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme

    private let cornerRadius: CGFloat
    private let shadowOffset: CGFloat
    private let padding: CGFloat
    private let fill: Color?
    private let isDashed: Bool
    @ViewBuilder private let content: () -> Content

    /// 26pt radius / 6pt shadow for standard cards; pass
    /// `ToyboxMetrics.smallCardRadius` + `ToyboxMetrics.smallShadow` for compact ones.
    init(
        cornerRadius: CGFloat = ToyboxMetrics.cardRadius,
        shadowOffset: CGFloat = ToyboxMetrics.cardShadow,
        padding: CGFloat = 20,
        fill: Color? = nil,
        isDashed: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.shadowOffset = shadowOffset
        self.padding = padding
        self.fill = fill
        self.isDashed = isDashed
        self.content = content
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        return content()
            .padding(padding)
            .toyboxSlab(
                fill: fill,
                outlineColor: isDashed ? theme.unavailableOutline : nil,
                outlineWidth: isDashed ? ToyboxMetrics.dashedOutlineWidth : ToyboxMetrics.outlineWidth,
                cornerRadius: cornerRadius,
                shadowOffset: shadowOffset,
                isDashed: isDashed
            )
    }
}
