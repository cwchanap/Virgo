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
    private let tint: ToyboxCandy?
    private let isDashed: Bool
    @ViewBuilder private let content: () -> Content

    /// 26pt radius / 6pt shadow for standard cards; pass
    /// `ToyboxMetrics.smallCardRadius` + `ToyboxMetrics.smallShadow` for compact ones.
    /// A `tint` pairs the pale fill with `tintedCardOutline`, dashed or not.
    init(
        cornerRadius: CGFloat = ToyboxMetrics.cardRadius,
        shadowOffset: CGFloat = ToyboxMetrics.cardShadow,
        padding: CGFloat = 20,
        tint: ToyboxCandy? = nil,
        isDashed: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.shadowOffset = shadowOffset
        self.padding = padding
        self.tint = tint
        self.isDashed = isDashed
        self.content = content
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        return content()
            .padding(padding)
            .toyboxSlab(
                fill: tint.map { theme.paleTint($0) },
                outlineColor: outlineColor(theme: theme),
                outlineWidth: isDashed ? ToyboxMetrics.dashedOutlineWidth : ToyboxMetrics.outlineWidth,
                cornerRadius: cornerRadius,
                shadowOffset: shadowOffset,
                isDashed: isDashed
            )
    }

    /// `unavailableOutline` is the colour only for an untinted dashed card; a
    /// tint always pairs with `tintedCardOutline`.
    private func outlineColor(theme: ToyboxTheme) -> Color? {
        if tint != nil { return theme.tintedCardOutline }
        return isDashed ? theme.unavailableOutline : nil
    }
}
