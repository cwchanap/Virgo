// Virgo/views/ToyboxAppShell.swift
import SwiftUI
#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

/// The four shell destinations in dock order. Raw values are the stable
/// identifier suffixes (`dock.songs`, …); case order is the Cmd-1…4 order.
enum AppDestination: String, CaseIterable, Identifiable, Sendable {
    case songs
    case metronome
    case scores
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .songs: return "Songs"
        case .metronome: return "Metronome"
        case .scores: return "Scores"
        case .settings: return "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .songs: return "music.note.list"
        case .metronome: return "metronome"
        case .scores: return "trophy"
        case .settings: return "gearshape"
        }
    }

    var accessibilityIdentifier: String { "dock." + rawValue }

    /// One-based position in `allCases` — the Cmd-digit in `ToyboxDock`.
    var shortcutDigit: Int {
        (Self.allCases.firstIndex(of: self) ?? 0) + 1
    }
}

/// Retained-destination shell (HPA-1014): fixed ZStack slots behind a
/// floating bottom dock. A destination is BUILT only on its first visit
/// (monotonic `visited` set) and never remounted or popped afterwards —
/// inactive slots stay mounted under `toyboxKeptMounted`, so child state,
/// scroll position and pushed stacks survive every switch and resize.
/// `isDestinationActive` is provided around each slot INCLUDING its stack
/// (Task 2's Input contract). Reselecting the current destination is a
/// no-op. The dock has its own row under the slots (not a window
/// overlay), so destination scroll content ends above it.
/// Every retained slot is bounded to the GeometryReader proposal in both
/// dimensions (explicit zero minimums + clipped): a maximum-only flexible
/// frame lets a child whose minimum layout exceeds the proposal (e.g.
/// a tall, non-scrolling stack in a short window) enlarge
/// the ZStack for ALL slots, hidden ones included, displacing the dock.
/// Oversized ACTIVE content stays reachable by scrolling inside its own
/// destination (MetronomeView owns a ScrollView); the shell only bounds.
struct ToyboxAppShell<Content: View>: View {
    let content: (AppDestination) -> Content

    @State private var selection: AppDestination
    @State private var visited: Set<AppDestination>
    /// Weak box for the window actually hosting this shell — resolved by
    /// `HostingWindowCapture` so focus resignation touches ONLY that
    /// window, never unrelated app windows/sheets.
    @State private var hostingWindowBox = HostingWindowBox()

    init(
        initialDestination: AppDestination = .songs,
        @ViewBuilder content: @escaping (AppDestination) -> Content
    ) {
        self.content = content
        _selection = State(initialValue: initialDestination)
        _visited = State(initialValue: [initialDestination])
    }

    var body: some View {
        // The dock takes its own row, not a safe-area inset: on iPad a
        // NavigationStack ignores an inset added outside it and runs under the dock.
        VStack(spacing: 0) {
            ZStack {
                ForEach(AppDestination.allCases) { destination in
                    if visited.contains(destination) {
                        // Bound the slot to the proposal the GeometryReader
                        // receives (the area above the dock row) in BOTH
                        // dimensions. Without the explicit zero minimums and
                        // the proxy maxima, a child taller than the proposal
                        // dictates the ZStack size even while hidden.
                        GeometryReader { proxy in
                            content(destination)
                                .frame(
                                    minWidth: 0,
                                    maxWidth: proxy.size.width,
                                    minHeight: 0,
                                    maxHeight: proxy.size.height
                                )
                                .clipped()
                                .environment(\.isDestinationActive, destination == selection)
                                .toyboxKeptMounted(isHidden: destination != selection)
                        }
                    }
                }
            }
            ToyboxDock(selection: selection, onSelect: select)
                .frame(maxWidth: .infinity)
                .padding(.bottom, ToyboxMetrics.dockBottomOffset)
        }
        // Slots are clipped to the area above the dock; paint the destination's
        // ground here so the dock and status-bar bands match it.
        .modifier(ShellGround(isToybox: selection == .songs || selection == .metronome))
        .tint(Palette.vermillion)
        // `.contain` keeps the container named without swallowing its
        // children: slot content and the four dock buttons (dock.* ids)
        // stay independently queryable.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("appTabShell")
        .background {
            HostingWindowCapture(box: hostingWindowBox)
                .frame(width: 0, height: 0)
        }
    }

    private func select(_ destination: AppDestination) {
        guard destination != selection else { return }
        visited.insert(destination)
        selection = destination
        resignStaleFocus()
    }

    /// Focus resignation is SHELL-SPECIFIC (never in the shared
    /// kept-mounted modifier): a parent container's focus binding cannot
    /// clear a binding owned by a descendant text field or capture
    /// control, and merely disabling the hidden slot must not be relied
    /// on to do it. Resigning the SHELL WINDOW's first responder
    /// collapses SwiftUI focus for whichever descendant actually holds
    /// it, without child cooperation — and ONLY that window: unrelated
    /// windows/sheets keep their responders untouched. The hosting
    /// window is resolved by `HostingWindowCapture` (not assumed to be
    /// the key window, which a Cmd-shortcut switch or a non-key hosted
    /// window would violate). Called only on a real selection change —
    /// reselect returns above and never touches focus.
    private func resignStaleFocus() {
        #if os(macOS)
        guard let window = hostingWindowBox.window,
              window.firstResponder !== window else { return }
        window.makeFirstResponder(nil)
        #elseif canImport(UIKit)
        hostingWindowBox.window?.endEditing(true)
        #endif
    }
}

// MARK: - Ground

/// The ground behind the dock. Songs and Metronome are on Toybox; the others keep the old
/// ground until their own tickets (VIRGO-46 removes the choice). Every
/// destination still gets the old `VirgoTheme`, which the other screens draw with.
private struct ShellGround: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let isToybox: Bool

    func body(content: Content) -> some View {
        let theme = VirgoTheme.resolve(.forColorScheme(colorScheme))
        let ground = isToybox ? ToyboxTheme.resolve(colorScheme).ground : theme.background
        content
            .environment(\.theme, theme)
            .background(ground.ignoresSafeArea())
    }
}

// MARK: - Hosting-window capture (focus-resign scope)

#if os(macOS)
private final class HostingWindowBox {
    weak var window: NSWindow?
}

private final class HostingWindowCaptureView: NSView {
    weak var box: HostingWindowBox?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        box?.window = window
    }
}

private struct HostingWindowCapture: NSViewRepresentable {
    let box: HostingWindowBox

    func makeNSView(context: Context) -> HostingWindowCaptureView {
        let view = HostingWindowCaptureView()
        view.box = box
        return view
    }

    func updateNSView(_ nsView: HostingWindowCaptureView, context: Context) {}
}
#elseif canImport(UIKit)
private final class HostingWindowBox {
    weak var window: UIWindow?
}

private final class HostingWindowCaptureView: UIView {
    weak var box: HostingWindowBox?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        box?.window = window
    }
}

private struct HostingWindowCapture: UIViewRepresentable {
    let box: HostingWindowBox

    func makeUIView(context: Context) -> HostingWindowCaptureView {
        let view = HostingWindowCaptureView()
        view.box = box
        return view
    }

    func updateUIView(_ uiView: HostingWindowCaptureView, context: Context) {}
}
#endif
