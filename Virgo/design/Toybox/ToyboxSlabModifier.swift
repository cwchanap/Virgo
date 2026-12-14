// Virgo/design/Toybox/ToyboxSlabModifier.swift
import SwiftUI

/// The single design-owned outlined-slab treatment: rounded fill, inset outline,
/// hard offset shadow (never blurred), and optional pressed shift into the
/// shadow footprint. Cards use it read-only; button styles drive `isPressed`.
struct ToyboxSlabModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    let fill: Color?
    let outlineColor: Color?
    let outlineWidth: CGFloat
    let cornerRadius: CGFloat
    let shadowOffset: CGFloat
    let isPressed: Bool
    let isDashed: Bool

    /// Approximates the mockup's CSS `2px dashed` unavailable outline.
    private static let dashPattern: [CGFloat] = [6, 5]

    func body(content: Content) -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let resolvedFill = fill ?? theme.card
        let resolvedOutline = outlineColor ?? theme.outline
        let style = StrokeStyle(lineWidth: outlineWidth, dash: isDashed ? Self.dashPattern : [])
        // Pressed shadowed slabs shift into their existing shadow footprint.
        // offset() leaves parent layout untouched, while the content shape below
        // keeps hit testing in that same unshifted frame (and off the shadow).
        let pressedShift: CGFloat = isPressed && shadowOffset > 0 ? shadowOffset : 0

        // `.circular` (true circular arcs) is REQUIRED for capsules/circles:
        // the default `.continuous` squircle at radius == height/2 bulges past
        // the straight edges under `.strokeBorder`, painting square tabs on
        // pills, toggles, knobs and round buttons. Regression-pinned by the
        // silhouette tests in `ToyboxActionsTests`.
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .circular)

        return content
            // Shadow + fill live in `.background` so the greedy shapes are sized
            // to the slab content; a direct ZStack child would absorb the whole
            // proposed size and blow up layout.
            .background(
                ZStack {
                    if shadowOffset > 0 && !isPressed {
                        shape
                            .fill(theme.shadow)
                            .offset(x: shadowOffset, y: shadowOffset)
                    }
                    shape.fill(resolvedFill)
                }
            )
            .overlay(
                // strokeBorder insets the outline so it stays inside bounds.
                shape.strokeBorder(resolvedOutline, style: style)
            )
            .offset(x: pressedShift, y: pressedShift)
            .contentShape(shape)
    }
}

extension View {
    /// Applies the Toybox slab treatment with the card defaults; pass explicit
    /// values for the real mockup variants (small slab, chip, confirm card...).
    func toyboxSlab(
        fill: Color? = nil,
        outlineColor: Color? = nil,
        outlineWidth: CGFloat = ToyboxMetrics.outlineWidth,
        cornerRadius: CGFloat = ToyboxMetrics.cardRadius,
        shadowOffset: CGFloat = ToyboxMetrics.cardShadow,
        isPressed: Bool = false,
        isDashed: Bool = false
    ) -> some View {
        modifier(
            ToyboxSlabModifier(
                fill: fill,
                outlineColor: outlineColor,
                outlineWidth: outlineWidth,
                cornerRadius: cornerRadius,
                shadowOffset: shadowOffset,
                isPressed: isPressed,
                isDashed: isDashed
            )
        )
    }
}
