import SwiftUI

// MARK: - Mode

/// Pure list/detail presentation decision from the available width and the
/// current detail-presentation flag. Geometry-driven only — never `UIDevice`
/// or `horizontalSizeClass`.
enum ToyboxListDetailMode: Equatable, Sendable {
    case split
    case list
    case detail

    /// `>= 800pt` always splits; below the breakpoint the `showsDetail` flag
    /// decides between the bare list and the detail-with-Back layout.
    static func mode(width: CGFloat, showsDetail: Bool) -> ToyboxListDetailMode {
        if width >= ToyboxMetrics.splitBreakpoint { return .split }
        return showsDetail ? .detail : .list
    }
}

// MARK: - Transition

/// The single production activation/Back state seam — `ToyboxListDetailFrame`
/// AND its unit tests call these functions directly, so the presentation
/// rules live in exactly one place.
enum ToyboxListDetailTransition {
    /// Selects `item` and opens the detail column. Activation ALWAYS opens
    /// the detail, even when re-tapping the already-selected row.
    static func activate<Selection>(
        _ item: Selection,
        selection: inout Selection?,
        showsDetail: inout Bool
    ) {
        selection = item
        showsDetail = true
    }

    /// Back dismisses the detail presentation ONLY — the selection is
    /// preserved so widening back to split (or re-activating) restores it.
    static func goBack(showsDetail: inout Bool) {
        showsDetail = false
    }
}

// MARK: - Frame

/// Toybox list + detail container: a fixed-width list column beside the
/// detail on wide canvases (`>= 800pt`), and a Back-button detail page on
/// narrow ones. Deliberately NOT `NavigationStack`/`NavigationSplitView` —
/// the caller owns `selection` and `showsDetail`, and resizing between wide
/// and narrow never resets either value. Without a `backLabel` the detail
/// draws its own way back.
struct ToyboxListDetailFrame<
    Selection: Hashable,
    ListContent: View,
    DetailContent: View,
    EmptyDetail: View
>: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding private var selection: Selection?
    private let listWidth: CGFloat
    private let columnSpacing: CGFloat
    private let backLabel: String?
    @Binding private var showsDetail: Bool
    private let listContent: (_ select: @escaping (Selection) -> Void) -> ListContent
    @ViewBuilder private let detail: (Selection) -> DetailContent
    @ViewBuilder private let emptyDetail: () -> EmptyDetail

    init(
        selection: Binding<Selection?>,
        showsDetail: Binding<Bool>,
        listWidth: CGFloat = ToyboxMetrics.defaultListWidth,
        columnSpacing: CGFloat = ToyboxMetrics.defaultColumnSpacing,
        backLabel: String? = nil,
        @ViewBuilder list: @escaping (_ select: @escaping (Selection) -> Void) -> ListContent,
        @ViewBuilder detail: @escaping (Selection) -> DetailContent,
        @ViewBuilder emptyDetail: @escaping () -> EmptyDetail
    ) {
        _selection = selection
        self.listWidth = listWidth
        self.columnSpacing = columnSpacing
        self.backLabel = backLabel
        _showsDetail = showsDetail
        self.listContent = list
        self.detail = detail
        self.emptyDetail = emptyDetail
    }

    var body: some View {
        GeometryReader { proxy in
            let mode = ToyboxListDetailMode.mode(width: proxy.size.width, showsDetail: showsDetail)
            ZStack(alignment: .topLeading) {
                // One list instance survives every mode. Remounting it in a
                // `switch` branch would drop ScrollView position and row state
                // on activation, Back, and every resize across the breakpoint.
                let width = mode == .split ? listWidth : proxy.size.width
                listContent(activate)
                    .frame(width: width, alignment: .topLeading)
                    .toyboxKeptMounted(isHidden: mode == .detail)
                    // On macOS the hosting view takes all the width it is offered, and centres the list in it.
                    .frame(width: width, alignment: .topLeading)

                if mode != .list {
                    detailLayer(mode: mode, width: proxy.size.width)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
    }

    @ViewBuilder
    private func detailLayer(mode: ToyboxListDetailMode, width: CGFloat) -> some View {
        // One VStack structure for both modes keeps `detailColumn` at the
        // same structural identity across the 800pt breakpoint — splitting
        // it across mode branches would remount it (losing its @State,
        // focus, and scroll offset) on every resize across the breakpoint.
        VStack(alignment: .leading, spacing: mode == .detail ? 14 : 0) {
            if mode == .detail, let backLabel {
                backHeader(backLabel)
            }
            detailColumn
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .padding(.leading, mode == .split ? listWidth + columnSpacing : 0)
        .frame(width: width, alignment: .topLeading)
    }

    private var detailColumn: some View {
        Group {
            if let selected = selection {
                detail(selected)
            } else {
                emptyDetail()
            }
        }
    }

    private func backHeader(_ label: String) -> some View {
        Button(action: goBack) {
            Text(label)
                .font(ToyboxType.rubik(15, weight: .extraBold))
                .foregroundStyle(ToyboxTheme.resolve(colorScheme).ink)
        }
        .buttonStyle(ToyboxBackHeaderButtonStyle())
        .accessibilityLabel(label)
    }

    /// Local copies keep the shared transition's `inout` calls out of the
    /// binding/state property wrappers.
    private func activate(_ item: Selection) {
        var nextSelection = selection
        var nextShowsDetail = showsDetail
        ToyboxListDetailTransition.activate(
            item,
            selection: &nextSelection,
            showsDetail: &nextShowsDetail
        )
        selection = nextSelection
        showsDetail = nextShowsDetail
    }

    private func goBack() {
        var nextShowsDetail = showsDetail
        ToyboxListDetailTransition.goBack(showsDetail: &nextShowsDetail)
        showsDetail = nextShowsDetail
    }
}

/// Renders the narrow-mode back header as one continuous interactive control so
/// tapping either the round chevron badge or its text label triggers `goBack()`.
private struct ToyboxBackHeaderButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let diameter = max(ToyboxMetrics.pillHeight, ToyboxMetrics.minTouchTarget)
        let pressed = configuration.isPressed && isEnabled
        return HStack(spacing: 12) {
            Image(systemName: "chevron.left")
                .font(ToyboxType.button)
                .foregroundStyle(theme.ink)
                .frame(width: diameter, height: diameter)
                .toyboxSlab(
                    fill: pressed ? theme.neutralChip : theme.card,
                    outlineColor: theme.outline,
                    outlineWidth: ToyboxMetrics.outlineWidth,
                    cornerRadius: diameter / 2,
                    shadowOffset: ToyboxMetrics.noShadow
                )
            configuration.label
        }
        .contentShape(Rectangle())
        .opacity(isEnabled ? 1 : 0.45)
    }
}
