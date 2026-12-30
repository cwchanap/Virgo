// Virgo/components/Toybox/ToyboxSheet.swift
import SwiftUI

// MARK: - Presentation modifier

/// The one shared Toybox `.sheet` presentation: every caller presents through
/// this, so the filled-sheet rule, the sheet margins and the content-fit sizing
/// live in exactly one place.
struct ToyboxSheetModifier<SheetContent: View>: ViewModifier {
    @Binding var isPresented: Bool
    /// The caller's geometry-driven compact decision. Width traits describe the
    /// device/orientation, not the width this sheet actually has in a narrow macOS
    /// window or an iPad split view, so the modifier does not infer this itself.
    let isCompactWidth: Bool
    @ViewBuilder let content: () -> SheetContent

    func body(content base: Content) -> some View {
        base
            .sheet(isPresented: $isPresented) {
                ToyboxSheetChrome(
                    isCompactWidth: isCompactWidth,
                    content: self.content
                )
            }
    }
}

/// Layout chrome inside the sheet: regular width gives 26pt padding on all
/// sides and caps the content at 680pt; compact width gives 16pt padding and
/// spans the sheet. The card colour fills the sheet in both cases. The content
/// is laid out as-is — each sheet's content owns its own scrolling.
struct ToyboxSheetChrome<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme

    /// Compact width: padding drops to 16pt and the 680pt max width goes.
    let isCompactWidth: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        // Hosted renders/tests read this paint (`presentationBackground` is
        // inert outside a real sheet); inside the sheet it also paints the
        // card colour over the system background behind safe areas.
        content()
            .frame(maxWidth: isCompactWidth ? nil : ToyboxMetrics.sheetMaxCardWidth)
            .frame(maxWidth: .infinity)
            .padding(isCompactWidth ? ToyboxMetrics.sheetCompactPadding : ToyboxMetrics.sheetPadding)
            .background(theme.card)
            .presentationBackground(theme.card)
            .modifier(ToyboxSheetFittedSizing())
    }
}

/// Size the sheet to its content where the system supports it:
/// `presentationSizing(.fitted)` needs iPadOS 18 / macOS 15 (deployment is
/// iOS 17.5 / macOS 15.0, so on iPadOS 17 the default sheet size is used).
private struct ToyboxSheetFittedSizing: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, iOS 18.0, *) {
            content.presentationSizing(.fitted)
        } else {
            content
        }
    }
}

extension View {
    /// Presents Toybox sheet content through the shared filled presentation.
    func toyboxSheet(
        isPresented: Binding<Bool>,
        isCompactWidth: Bool,
        @ViewBuilder content: @escaping () -> some View
    ) -> some View {
        modifier(ToyboxSheetModifier(isPresented: isPresented, isCompactWidth: isCompactWidth, content: content))
    }
}
