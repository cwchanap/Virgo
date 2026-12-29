// Virgo/components/Toybox/ToyboxSheet.swift
import SwiftUI

// MARK: - Sheet style

/// The two chrome treatments the shared Toybox sheet can draw around its
/// card (VIRGO-39): **floating** — the sheet's own background is clear so the
/// card shows its outline and hard shadow; **filled** — the card colour
/// fills the whole sheet, and the card drops its outline and shadow. No
/// supported platform currently draws a clear sheet, so production resolves
/// to `filled` at every width and `floating` is reached only by tests.
enum ToyboxSheetStyle: Equatable, Sendable {
    case floating
    case filled

    /// Whether this platform draws a `.sheet` with a truly clear background,
    /// so a card's outline and its whole hard shadow show with no opaque
    /// system panel behind or around the card (a soft system shadow is not a
    /// panel). Set by the VIRGO-39 real-sheet evidence, not by taste — no
    /// platform does: iPadOS 26.5 real-sheet probe on 2026-12-26 shows a
    /// system panel behind a clear-background sheet
    /// (`probe/sheet-ipad-floating-attempt.png`), and the macOS CI UI-test
    /// screenshots of 2026-12-29 (GitHub run 52416052929) show an opaque
    /// light-grey system panel surrounding the floating card on all four
    /// sides. Both platforms therefore resolve filled at every width; the
    /// floating style stays in code and tests because it is the spec's
    /// two-style design and may fit a future platform.
    static var platformDrawsClearSheet: Bool {
        false
    }

    /// "Compact → filled, otherwise platform rule." Pure so tests can pin the
    /// rule without presenting; `nil` size class (macOS) follows the platform.
    static func resolve(
        horizontalSizeClass: UserInterfaceSizeClass?,
        platformDrawsClearSheet: Bool
    ) -> ToyboxSheetStyle {
        if horizontalSizeClass == .compact { return .filled }
        return platformDrawsClearSheet ? .floating : .filled
    }

    /// The style this platform/size class resolves to right now.
    static func current(horizontalSizeClass: UserInterfaceSizeClass?) -> ToyboxSheetStyle {
        resolve(horizontalSizeClass: horizontalSizeClass, platformDrawsClearSheet: platformDrawsClearSheet)
    }
}

// MARK: - Presentation modifier

/// The one shared Toybox `.sheet` presentation: every caller presents its
/// card through this, so the floating/filled rule, the sheet margins and the
/// content-fit sizing live in exactly one place. The content closure receives
/// the resolved style, because the card itself changes with it (filled drops
/// outline and shadow; compact content spans the sheet).
struct ToyboxSheetModifier<SheetContent: View>: ViewModifier {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @Binding var isPresented: Bool
    @ViewBuilder let content: (ToyboxSheetStyle) -> SheetContent

    func body(content base: Content) -> some View {
        base
            .sheet(isPresented: $isPresented) {
                let style = ToyboxSheetStyle.current(horizontalSizeClass: horizontalSizeClass)
                ToyboxSheetChrome(
                    style: style,
                    isCompactWidth: horizontalSizeClass == .compact,
                    content: { self.content(style) }
                )
            }
    }
}

/// Layout chrome inside the sheet: regular width (floating or filled) gives
/// 26pt padding on all sides and caps the card at 680pt so the whole 10pt
/// hard shadow stays inside the sheet bounds; filled at compact width gives
/// 16pt padding and lets the card colour span the sheet. The content is laid
/// out as-is — each sheet's content owns its own scrolling (the song sheet
/// scrolls inside its card, so the card's outline and shadow stay put).
struct ToyboxSheetChrome<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme

    let style: ToyboxSheetStyle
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
            .background(style == .filled ? theme.card : Color.clear)
            .presentationBackground(style == .floating ? Color.clear : theme.card)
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
    /// Presents Toybox sheet content through the shared presentation. The
    /// closure receives the resolved `ToyboxSheetStyle` so the card can drop
    /// its outline and shadow in the filled style.
    func toyboxSheet(
        isPresented: Binding<Bool>,
        @ViewBuilder content: @escaping (ToyboxSheetStyle) -> some View
    ) -> some View {
        modifier(ToyboxSheetModifier(isPresented: isPresented, content: content))
    }
}
