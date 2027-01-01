// VirgoTests/ToyboxAppShellEnvironmentTests.swift
import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
@Suite("Toybox app shell environment")
struct ToyboxAppShellEnvironmentTests {
    @MainActor
    @Test("real Metronome inherits the shared environment objects inside the hosted shell")
    func realMetronomeInheritsSharedEnvironmentObject() {
        let metronome = MetronomeEngine(audioDriver: RecordingAudioDriver())
        let session = HostedAccessibilitySession(
            of: ShellMetronomeHarness()
                .environmentObject(metronome)
                .environmentObject(MetronomeControls(metronome: metronome)),
            viewport: CGSize(width: 1280, height: 1000)
        )
        defer { session.close() }

        let press = session.press(targetLabel: "Metronome")
        #expect(press.found && press.accepted, "dock press for real Metronome failed")
        let labels = session.labels().labels
        #expect(
            labels.contains("Play one test click"),
            "real Metronome controls did not render inside the shell: \(labels)"
        )
    }
}

/// Real Metronome destination inside the production shell, with stand-ins for
/// the other slots. The environment objects are injected only above the shell,
/// as in the app.
private struct ShellMetronomeHarness: View {
    @State private var selection = AppDestination.songs

    var body: some View {
        ToyboxAppShell(selection: $selection) { destination in
            if destination == .metronome {
                MetronomeView()
            } else {
                Text("\(destination.title) content")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(destination.title) content")
            }
        }
    }
}
#endif
