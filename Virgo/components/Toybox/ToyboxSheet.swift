// Virgo/components/Toybox/ToyboxSheet.swift
import SwiftUI

// MARK: - Sheet style

/// The two chrome treatments the shared Toybox sheet can draw around its
/// card (VIRGO-39): **floating** — the sheet's own background is clear so the
/// card shows its outline and hard shadow; **filled** — the card colour
/// fills the whole sheet, and the card drops its outline and shadow.
enum ToyboxSheetStyle: Equatable, Sendable {
    case floating
    case filled

    /// Whether this platform draws a `.sheet` with a truly clear background,
    /// so a card's outline and its whole hard shadow show with no opaque
    /// system panel behind or around the card (a soft system shadow is not a
    /// panel). Set by the VIRGO-39 real-sheet probe, not by taste: iPadOS 26.5
    /// verified floating 2026-12-26 (`probe/sheet-ipad.png`: outline and whole
    /// hard shadow visible over the dimmed app, nothing clipped). macOS keeps
    /// floating by the same rule — its probe run is blocked by a wedged GUI
    /// session on the dev host (WindowServer denies front rights to newly
    /// launched apps, so the app cannot open a window; task-1 report), not by
    /// any observed sheet behaviour.
    static let platformDrawsClearSheet: Bool = true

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
                ToyboxSheetChrome(style: style, content: { self.content(style) })
            }
    }
}

/// Layout chrome inside the sheet: floating gives the card up to 680pt and a
/// 26pt margin so the whole hard shadow stays inside the sheet bounds;
/// filled lets the card colour fill the sheet with 16pt side padding. The
/// content scrolls when it does not fit.
private struct ToyboxSheetChrome<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme

    let style: ToyboxSheetStyle
    @ViewBuilder let content: () -> Content

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        ScrollView {
            content()
                .frame(maxWidth: style == .floating ? ToyboxMetrics.sheetMaxCardWidth : nil)
                .frame(maxWidth: .infinity)
                .padding(style == .floating ? ToyboxMetrics.sheetPadding : 0)
                .padding(.horizontal, style == .filled ? ToyboxMetrics.sheetCompactSidePadding : 0)
        }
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
