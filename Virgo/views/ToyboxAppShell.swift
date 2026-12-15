// Virgo/views/ToyboxAppShell.swift
import SwiftUI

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
/// no-op. The dock lives in the bottom safe-area inset (not a window
/// overlay), so destination scroll content reserves space above it.
struct ToyboxAppShell<Content: View>: View {
    @ViewBuilder let content: (AppDestination) -> Content

    @State private var selection: AppDestination = .songs
    @State private var visited: Set<AppDestination> = [.songs]
    /// Shell-owned focus flag, cleared on every real selection change.
    /// Focus resignation lives here only — the shared kept-mounted
    /// modifier never touches it (see ToyboxKeptMountedModifier).
    @FocusState private var isShellFocused: Bool

    var body: some View {
        ZStack {
            ForEach(AppDestination.allCases) { destination in
                if visited.contains(destination) {
                    content(destination)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .environment(\.isDestinationActive, destination == selection)
                        .toyboxKeptMounted(isHidden: destination != selection)
                }
            }
        }
        .focused($isShellFocused)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ToyboxDock(selection: selection, onSelect: select)
                .frame(maxWidth: .infinity)
                .padding(.bottom, ToyboxMetrics.dockBottomOffset)
        }
        // `.contain` keeps the container named without swallowing its
        // children: slot content and the four dock buttons (dock.* ids)
        // stay independently queryable.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("appTabShell")
    }

    private func select(_ destination: AppDestination) {
        guard destination != selection else { return }
        visited.insert(destination)
        selection = destination
        isShellFocused = false
    }
}
