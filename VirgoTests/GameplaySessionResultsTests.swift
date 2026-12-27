//
//  GameplaySessionResultsTests.swift
//  VirgoTests
//
//  The results screen inside a hosted `GameplayView`.
//

#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import Virgo

@Suite("Results over gameplay", .serialized)
@MainActor
struct GameplaySessionResultsTests {
    /// SwiftUI can lay out a closed window once more, which reads the chart's store.
    private static var keptStores: [TestContainer] = []

    private func makeViewModel() async throws -> GameplayViewModel {
        let rendered = try DrumTabFixtureHarness.render(DrumTabFixtureCatalog.multiRowStableWidths)
        Self.keptStores.append(rendered.container)
        let viewModel = GameplayViewModel(
            chart: rendered.chart,
            metronome: GameplayViewModelTestSupport.makeMetronome(),
            practiceSettings: GameplayViewModelTestSupport.makeSettings(),
            scorePersistence: ScorePersistenceService(modelContext: rendered.container.context)
        )
        await viewModel.loadChartData()
        await viewModel.setupGameplay(loadPersistedSpeed: false)
        return viewModel
    }

    private func frames(_ host: HostedGameplay) -> [HostedAccessibilityElementFrameInfo] {
        hostedAccessibilityFrames(in: host.window, hostingView: host.hostingView)
    }

    private func press(_ label: String, in host: HostedGameplay) {
        let restoreEnhancedUI = setEnhancedUserInterface()
        defer { restoreEnhancedUI() }
        let outcome = pressLabeledElement(roots: [host.hostingView, host.window], targetLabel: label)
        #expect(outcome.found && outcome.accepted, "\(label): \(outcome)")
        pumpHostedLayout(host.hostingView)
    }

    /// Runs the event loop until `condition` holds, for at most three seconds.
    private func wait(_ host: HostedGameplay, until condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(3)
        while !condition(), Date() < deadline { pumpHostedLayout(host.hostingView) }
    }

    private func render(_ view: NSHostingView<AnyView>, _ scheme: ColorScheme, to name: String) throws -> Data {
        view.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        pumpHostedLayout(view)
        let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        let png = try #require(rep.representation(using: .png, properties: [:]))
        let url = sessionResultsArtifact(name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try png.write(to: url)
        return png
    }

    @Test("results cover gameplay, and Play again brings the same sheet back")
    func resultsCoverGameplay() async throws {
        try await TestSetup.withTestSetup {
            let size = CGSize(width: 1280, height: 832)
            let viewModel = try await makeViewModel()
            let host = try hostFullGameplay(viewModel: viewModel, viewport: size)
            defer {
                viewModel.cleanup()
                host.window.orderOut(nil)
            }
            viewModel.startPlayback()
            let playing = frames(host)
            #expect(playing.contains { $0.label == "Pause" })
            let bounds = host.window.frame.insetBy(dx: -0.5, dy: -0.5)
            for element in playing where element.identifier.hasPrefix("gameplay") {
                #expect(element.frame.minX >= bounds.minX && element.frame.maxX <= bounds.maxX, "\(element)")
            }
            _ = try render(host.hostingView, .light, to: "gameplay-playing-light")
            _ = try render(host.hostingView, .dark, to: "gameplay-playing-dark")

            viewModel.skipToEnd()
            pumpHostedLayout(host.hostingView)

            let results = frames(host)
            #expect(results.contains { $0.identifier == "gameplayRoot" })
            #expect(results.contains { $0.identifier == "sessionResults" })
            #expect(!results.contains { ["Pause", "Play", "Skip to end"].contains($0.label) })

            let alone = NSHostingView(rootView: AnyView(SessionResultsView(
                content: try #require(viewModel.sessionResults), onPlayAgain: {}, onDone: {}
            )))
            alone.frame = CGRect(origin: .zero, size: size)
            // In a window of its own, so that both renders use the same colour space.
            let window = NSWindow(
                contentRect: alone.frame, styleMask: [.borderless], backing: .buffered, defer: false
            )
            window.contentView = alone
            window.orderBack(nil)
            defer { window.orderOut(nil) }
            for (scheme, name) in [(ColorScheme.light, "light"), (.dark, "dark")] {
                let over = try render(host.hostingView, scheme, to: "results-over-gameplay-\(name)")
                let expected = try render(alone, scheme, to: "results-alone-\(name)")
                #expect(over == expected, "gameplay pixels show in \(name)")
            }

            press("Play again", in: host)

            #expect(viewModel.isPlaying)
            let again = frames(host)
            #expect(again.contains { $0.label == "Pause" })
            #expect(!again.contains { $0.identifier == "sessionResults" })
            #expect(firstHostedScrollView(in: host.hostingView) === host.scrollView, "the sheet was made again")
        }
    }

    @Test("a window too short for gameplay is cut at the bottom, not at the back button")
    func shortWindow() async throws {
        try await TestSetup.withTestSetup {
            let viewModel = try await makeViewModel()
            let host = try hostFullGameplay(viewModel: viewModel, viewport: CGSize(width: 1024, height: 300))
            defer {
                viewModel.cleanup()
                host.window.orderOut(nil)
            }
            let back = try #require(frames(host).first { $0.identifier == "gameplayBackButton" })
            #expect(host.window.frame.contains(back.frame), "\(back.frame) in \(host.window.frame)")
        }
    }

    @Test("a Play again without the MIDI kit shows the alert over the first row")
    func blockedReplay() async throws {
        try await TestSetup.withTestSetup {
            let viewModel = try await makeViewModel()
            let host = try hostFullGameplay(viewModel: viewModel, viewport: CGSize(width: 1024, height: 700))
            defer {
                viewModel.cleanup()
                host.window.orderOut(nil)
            }
            let offset = { firstHostedScrollView(in: host.hostingView)?.contentView.bounds.origin.y ?? 0 }
            let start = offset()
            viewModel.isPlaying = true
            pumpHostedLayout(host.hostingView)
            let laterNote = try #require(viewModel.cachedRhythmNoteTargets.last)
            viewModel.updateContinuousVisualsForTesting(elapsedTime: laterNote.targetSecondsAtOneX)
            // The animated auto-scroll needs the display on, so the test puts the sheet
            // where it would end.
            let sheet = try #require(firstHostedScrollView(in: host.hostingView))
            let rowTop = viewModel.cachedNotationRowAnchorTops[viewModel.currentRow]
            sheet.contentView.scroll(to: NSPoint(x: 0, y: rowTop))
            sheet.reflectScrolledClipView(sheet.contentView)
            pumpHostedLayout(host.hostingView)
            #expect(offset() > start + 50, "row \(viewModel.currentRow), offset \(offset())")

            viewModel.skipToEnd()
            pumpHostedLayout(host.hostingView)
            let (settings, userDefaults, suiteName) = TestInputSettingsManager.makeIsolated(
                suiteName: "GameplaySessionResultsTests.blockedReplay"
            )
            defer { userDefaults.removePersistentDomain(forName: suiteName) }
            viewModel.inputManager = .missingRequiredKit(settingsManager: settings)
            press("Play again", in: host)

            #expect(!viewModel.isPlaying)
            #expect(frames(host).contains { $0.identifier == "gameplayMIDIAlertBar" })
            #expect(abs(offset() - start) < 1)
            _ = try render(host.hostingView, .light, to: "blocked-replay-light")
        }
    }

    @Test("the notation follows a resize while results show")
    func resizeUnderResults() async throws {
        try await TestSetup.withTestSetup {
            let viewModel = try await makeViewModel()
            let host = try hostFullGameplay(viewModel: viewModel, viewport: CGSize(width: 1280, height: 832))
            defer {
                viewModel.cleanup()
                host.window.orderOut(nil)
            }
            wait(host) { viewModel.cachedLayoutRowWidth > 1_000 }
            viewModel.startPlayback()
            viewModel.skipToEnd()
            pumpHostedLayout(host.hostingView)
            #expect(viewModel.cachedLayoutRowWidth > 1_000)

            host.window.setContentSize(NSSize(width: 834, height: 1194))
            wait(host) { viewModel.cachedLayoutRowWidth == GameplayLayout.maxRowWidth }

            #expect(viewModel.sessionResults != nil)
            #expect(viewModel.cachedLayoutRowWidth == GameplayLayout.maxRowWidth)
            press("Play again", in: host)
            #expect(viewModel.isPlaying)
            _ = try render(host.hostingView, .light, to: "gameplay-after-resize-light")
        }
    }
}
#endif
