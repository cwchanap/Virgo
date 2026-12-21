// VirgoTests/ToyboxAppShellTests.swift
import SwiftUI
import Testing
@testable import Virgo

@Suite("Toybox app shell")
struct ToyboxAppShellTests {
    // MARK: - Destination derivations (pure, all platforms)

    @Test("destinations derive dock IDs and Cmd digits from case order")
    func destinationDerivations() {
        #expect(AppDestination.allCases.map(\.rawValue) == ["songs", "metronome", "scores", "settings"])
        #expect(AppDestination.allCases.first == .songs, "shell default selection is Songs")
        for destination in AppDestination.allCases {
            #expect(destination.accessibilityIdentifier == "dock." + destination.rawValue)
            #expect(destination.shortcutDigit == AppDestination.allCases.firstIndex(of: destination)! + 1)
        }
        #expect(AppDestination.songs.accessibilityIdentifier == "dock.songs")
        #expect(AppDestination.settings.shortcutDigit == 4)
    }

#if os(macOS)
    // MARK: - Hosted shell seam (real ToyboxAppShell, stand-in destinations)

    @MainActor
    @Test("hosted shell: dock presses expose only the active slot; visits mount once; child state survives")
    func hostedDockFlowRetainsDestinations() {
        let state = ShellStandInState()
        let session = HostedAccessibilitySession(
            of: ShellTestHarness(state: state, showsScrollList: false),
            viewport: CGSize(width: 1280, height: 832)
        )
        defer { session.close() }

        // Initial mount builds Songs only — Metronome is never eager.
        Self.assertOnlyContent(on: session, active: .songs, context: "initial mount")
        #expect(state.appearCounts[.songs] == 1)
        #expect(state.appearCounts[.metronome] == nil, "Metronome must not be built before first visit")
        #expect(state.activeByDestination[.songs] == true)
        #expect(state.enabledByDestination[.songs] == true)

        Self.mutateSongsChildState(on: session)
        Self.pressDock(on: session, .songs, context: "reselect Songs")
        Self.assertSongsChildStateRetained(on: session, state: state, context: "after reselect")

        Self.pressDock(on: session, .metronome, context: "Songs→Metronome")
        #expect(
            !session.labels().labels.contains("Songs pushed detail"),
            "pushed route must be hidden (not popped) while Songs is inactive"
        )
        #expect(state.appearCounts[.metronome] == 1)
        #expect(state.activeByDestination[.songs] == false, "hidden slot must report inactive")
        #expect(state.activeByDestination[.metronome] == true)
        #expect(state.enabledByDestination[.songs] == false, "hidden slot must report disabled")
        #expect(state.enabledByDestination[.metronome] == true)

        Self.pressDock(on: session, .scores, context: "Metronome→Scores")
        #expect(state.appearCounts[.scores] == 1)
        Self.pressDock(on: session, .settings, context: "Scores→Settings")
        #expect(state.appearCounts[.settings] == 1)

        Self.pressDock(on: session, .songs, context: "Settings→Songs")
        Self.assertSongsChildStateRetained(on: session, state: state, context: "after Settings→Songs")
        #expect(state.enabledByDestination[.songs] == true)
        #expect(state.enabledByDestination[.settings] == false, "hidden slot must report disabled")
        for destination in AppDestination.allCases {
            #expect(
                state.appearCounts[destination] == 1,
                "\(destination.title) remounted: appeared \(String(describing: state.appearCounts[destination]))x"
            )
        }
    }

#endif
}
