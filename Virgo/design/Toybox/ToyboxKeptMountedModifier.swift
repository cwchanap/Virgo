// Virgo/design/Toybox/ToyboxKeptMountedModifier.swift
import SwiftUI

/// The shared hide-but-keep layer: the view stays MOUNTED (state, scroll
/// position and any pushed detail inside it survive) while a hidden slot is
/// invisible, non-interactive, absent from the accessibility tree and
/// disabled. Extracted verbatim from `ToyboxListDetailFrame`'s list layer so
/// the frame and `ToyboxAppShell` share one retention rule. Focus
/// resignation deliberately stays out — it is shell-specific.
struct ToyboxKeptMountedModifier: ViewModifier {
    let isHidden: Bool

    func body(content: Content) -> some View {
        content
            .opacity(isHidden ? 0 : 1)
            .allowsHitTesting(!isHidden)
            .accessibilityHidden(isHidden)
            .disabled(isHidden)
    }
}

extension View {
    /// Hides a still-mounted view (opacity / hit testing / accessibility /
    /// disabled) without unmounting it — never use this to imply the view
    /// disappeared.
    func toyboxKeptMounted(isHidden: Bool) -> some View {
        modifier(ToyboxKeptMountedModifier(isHidden: isHidden))
    }
}
