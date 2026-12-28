//
//  MetronomeScreenTests.swift
//  VirgoTests
//
//  Hosted checks and renders of the Metronome screen. Sizes are the space above the dock.
//

#if os(macOS)
import SwiftUI
import Testing
@testable import Virgo

@Suite("Metronome screen", .serialized)
@MainActor
struct MetronomeScreenTests {
    private struct Board {
        let name: String
        let size: CGSize
        var tempo = 120
        var timeSignature = TimeSignature.fourFour
        /// None shows the stopped screen.
        var beat: Int?
    }

    private func session(_ rig: MetronomeTestRig, _ size: CGSize) -> HostedAccessibilitySession {
        HostedAccessibilitySession(
            of: MetronomeScreen(metronome: rig.metronome, controls: rig.controls), viewport: size
        )
    }

    private func playingPads(_ labels: [String]) -> [String] {
        labels.filter { $0.hasSuffix("playing") }
    }

    /// Honors `TOYBOX_ARTIFACT_DIR`, like the other Toybox render tests.
    private func snapshot(_ session: HostedAccessibilitySession, _ name: String) throws {
        let custom = ProcessInfo.processInfo.environment["TOYBOX_ARTIFACT_DIR"] ?? ""
        let directory = custom.isEmpty
            ? FileManager.default.temporaryDirectory.appendingPathComponent("toybox-artifacts")
            : URL(fileURLWithPath: custom, isDirectory: true)
        for (scheme, suffix) in [(ColorScheme.light, "light"), (.dark, "dark")] {
            let url = directory.appendingPathComponent("metronome-\(name)-\(suffix).png")
            try session.snapshot(to: url, colorScheme: scheme)
        }
    }

    // MARK: - Behaviour

    @Test("one pad at most reads playing, and beat 1 is the larger downbeat", arguments: 2...5)
    func beatRow(beats: Int) throws {
        for litBeat in [nil] + (1...beats).map(Optional.some) {
            let session = HostedAccessibilitySession(
                of: MetronomeBeatRow(
                    beats: beats,
                    litBeat: litBeat,
                    sizes: MetronomePadSizes(downbeat: 72, other: 60, spacing: 18)
                ),
                viewport: CGSize(width: 500, height: 120)
            )
            defer { session.close() }
            let pads = session.frames().filter { $0.label.first?.isNumber == true }
            try #require(pads.count == beats)
            let lit = pads.filter { $0.label.hasSuffix("playing") }.compactMap { $0.label.first }
            #expect(lit == (litBeat.map { [Character(String($0))] } ?? []))
            #expect(pads[0].label.contains("downbeat"))
            #expect(pads.dropFirst().allSatisfy { !$0.label.contains("downbeat") })
            #expect(pads.dropFirst().allSatisfy { $0.frame.width < pads[0].frame.width })
        }
    }

    @Test("Play starts what the screen shows and lights one pad; Stop leaves none lit")
    func playAndStop() async throws {
        let rig = MetronomeTestRig()
        let session = session(rig, CGSize(width: 1024, height: 452))
        defer {
            session.close()
            rig.finish()
        }

        #expect(session.press(targetLabel: "Faster by 10 BPM").accepted)
        #expect(session.press(targetLabel: "5/4").accepted)
        #expect(session.press(targetLabel: "Play").accepted)
        try await rig.waitUntil("playback starts") { rig.metronome.isEnabled }
        #expect(rig.metronome.bpm == 130)
        #expect(rig.metronome.timeSignature == .fiveFour)
        #expect(playingPads(session.labels().labels).count == 1)

        #expect(session.press(targetLabel: "Stop").accepted)
        try await rig.waitUntil("playback stops") { !rig.metronome.isEnabled }
        let labels = session.labels().labels
        #expect(playingPads(labels).isEmpty)
        #expect(labels.contains("Play"))
    }

    @Test("a shorter bar chosen on beat 5 starts again at beat 1 and lights one of its pads")
    func signatureWhileRunning() async throws {
        // A slow tempo, so that few beats pass before the labels are read.
        let rig = MetronomeTestRig(tempo: 60, timeSignature: .fiveFour)
        let session = session(rig, CGSize(width: 1024, height: 452))
        defer {
            session.close()
            rig.finish()
        }
        try await rig.play(beat: 5)
        #expect(playingPads(session.labels().labels) == ["5, playing"])

        rig.controls.setTimeSignature(.twoFour)
        #expect(rig.metronome.timeSignature == .twoFour)
        try await rig.waitUntil("beat 1 is lit") { rig.controls.litBeat == 1 }
        // The real timer runs now. On a slow machine it can reach beat 2 before the labels are read.
        let playing = playingPads(session.labels().labels)
        #expect(playing == ["1, downbeat, playing"] || playing == ["2, playing"], "\(playing)")

        rig.controls.togglePlayback()
        try await rig.waitUntil("playback stops") { !rig.metronome.isEnabled }
        #expect(playingPads(session.labels().labels).isEmpty)
    }

    @Test("two windows show and change the same metronome, and so does one opened later")
    func windowsShareTheMetronome() async throws {
        let rig = MetronomeTestRig(timeSignature: .twoFour)
        func window() -> HostedAccessibilitySession {
            HostedAccessibilitySession(
                of: MetronomeView().environmentObject(rig.metronome).environmentObject(rig.controls),
                viewport: CGSize(width: 1024, height: 452)
            )
        }
        let first = window()
        let second = window()
        defer {
            first.close()
            second.close()
            rig.finish()
        }

        #expect(second.press(targetLabel: "Play").accepted)
        try await rig.waitUntil("playback starts") { rig.metronome.isEnabled }
        #expect(first.press(targetLabel: "Faster by 10 BPM").accepted)
        try await rig.waitUntil("the wait starts") { rig.waits.count == 1 }

        // The other window stops, goes from 130 to 110 and plays again before that wait ends.
        #expect(second.press(targetLabel: "Stop").accepted)
        try await rig.waitUntil("playback stops") { !rig.metronome.isEnabled }
        #expect(second.press(targetLabel: "Slower by 10 BPM").accepted)
        #expect(second.press(targetLabel: "Slower by 10 BPM").accepted)
        #expect(second.press(targetLabel: "Play").accepted)
        try await rig.waitUntil("playback starts again") { rig.metronome.isEnabled }
        await rig.endWait(0)
        #expect(rig.metronome.bpm == 110)

        #expect(second.press(targetLabel: "5/4").accepted)
        let later = window()
        defer { later.close() }
        for session in [first, second, later] {
            let dump = session.labels()
            let labels = dump.labels
            #expect(dump.values.contains("110 BPM"), "another tempo: \(dump.values)")
            #expect(labels.contains("Stop"))
            #expect(labels.contains { $0 == "5" || $0 == "5, playing" }, "no fifth pad: \(labels)")
        }
    }

    @Test("a waiting tempo still reaches the running engine when the screen goes away")
    func screenGoesAway() async throws {
        let rig = MetronomeTestRig()
        defer { rig.finish() }
        let screen = ScreenSwitch()
        let session = HostedAccessibilitySession(
            of: SwitchedScreen(screen: screen, rig: rig), viewport: CGSize(width: 1024, height: 452)
        )
        defer { session.close() }
        _ = session.labels()
        try await rig.play()
        rig.controls.setTempo(123)
        try await rig.waitUntil("the wait starts") { rig.waits.count == 1 }

        screen.isShown = false
        #expect(!session.labels().labels.contains("Stop"))
        await rig.endWait(0)
        #expect(rig.metronome.bpm == 123)
    }

    // MARK: - Renders

    private static let boards = [
        Board(name: "1280-stopped", size: CGSize(width: 1280, height: 744)),
        Board(name: "1280-running", size: CGSize(width: 1280, height: 744), beat: 2),
        Board(
            name: "1280-five", size: CGSize(width: 1280, height: 744),
            tempo: 92, timeSignature: .fiveFour, beat: 1
        ),
        Board(name: "1024-mac-window", size: CGSize(width: 1024, height: 452), beat: 2),
        Board(name: "834-portrait", size: CGSize(width: 834, height: 1106), tempo: 200, beat: 3),
        Board(name: "390-stopped", size: CGSize(width: 390, height: 756)),
        Board(
            name: "390-five", size: CGSize(width: 390, height: 756),
            tempo: 92, timeSignature: .fiveFour, beat: 5
        )
    ]

    @Test("every board fits without scrolling", arguments: boards.indices)
    func board(index: Int) async throws {
        let board = Self.boards[index]
        let rig = MetronomeTestRig(tempo: board.tempo, timeSignature: board.timeSignature)
        let session = session(rig, board.size)
        defer {
            session.close()
            rig.finish()
        }
        if let beat = board.beat { try await rig.play(beat: beat) }

        let geometry = try #require(session.scrollGeometry())
        #expect(geometry.contentHeight <= geometry.viewportHeight + 1, "\(board.name) scrolls")
        try expectControls(in: session, isPlaying: board.beat != nil, insideHeight: true, board.name)
        try snapshot(session, board.name)
    }

    @Test(
        "in a tight window nothing is too wide, and Play can be reached by scrolling",
        arguments: [CGSize(width: 320, height: 480), CGSize(width: 520, height: 392)]
    )
    func tightWindow(size: CGSize) throws {
        let rig = MetronomeTestRig(timeSignature: .fiveFour)
        let session = session(rig, size)
        defer { session.close() }

        let geometry = try #require(session.scrollGeometry())
        #expect(geometry.contentHeight > geometry.viewportHeight)
        try expectControls(in: session, isPlaying: false, insideHeight: false, "\(size)")

        let bottom = geometry.contentHeight - geometry.viewportHeight
        let reached = try #require(session.scrollTo(y: bottom))
        // Play is the last row, so it is on screen at the end of the content.
        #expect(abs(reached - bottom) <= 2)
        try snapshot(session, "\(Int(size.width))-tight")
    }

    private func expectControls(
        in session: HostedAccessibilitySession,
        isPlaying: Bool,
        insideHeight: Bool,
        _ context: String
    ) throws {
        let window = session.hostingWindowFrame
        let frames = session.frames()
        let labels = [
            isPlaying ? "Stop" : "Play", "Play one test click", "Tempo", "Volume",
            "Slower by 10 BPM", "Slower by 1 BPM", "Faster by 1 BPM", "Faster by 10 BPM",
            "2/4", "3/4", "4/4", "5/4"
        ]
        for label in labels {
            #expect(frames.contains { $0.label == label }, "\(context): no \(label)")
        }
        for element in frames where labels.contains(element.label) || element.label.first?.isNumber == true {
            let frame = element.frame
            #expect(
                frame.minX >= window.minX && frame.maxX <= window.maxX,
                "\(context): \(element.label) is wider than the window"
            )
            guard insideHeight else { continue }
            #expect(
                frame.minY >= window.minY && frame.maxY <= window.maxY,
                "\(context): \(element.label) is outside the window"
            )
        }
    }

    // MARK: - Confetti

    @Test("confetti keeps 8pt from the card and its shadow, and shows from 1100pt", arguments: [1099, 1100, 1180, 1280])
    func confetti(width: Int) throws {
        let size = CGSize(width: width, height: 744)
        let rig = MetronomeTestRig()
        let bitmap = try rasterizeHostedView(
            MetronomeScreen(metronome: rig.metronome, controls: rig.controls), size: size, colorScheme: .light
        )
        let cardWidth = MetronomeLayout(size: size).cardWidth
        // The card is drawn on whole pixels. The pixel beside it can hold a trace of its rounded corners.
        let cardStart = Int(((CGFloat(width) - cardWidth) / 2).rounded())
        let shadowEnd = Int(((CGFloat(width) + cardWidth) / 2 + ToyboxMetrics.cardShadow).rounded())
        // Below the header, down to the end of the screen.
        let rows = 110..<bitmap.height

        #expect(paintedPixels(bitmap, columns: (cardStart - 8)..<(cardStart - 1), rows: rows) == 0)
        #expect(paintedPixels(bitmap, columns: (shadowEnd + 1)..<(shadowEnd + 8), rows: rows) == 0)
        let shapes = paintedPixels(bitmap, columns: 0..<(cardStart - 1), rows: rows)
        #expect(width < 1100 ? shapes == 0 : shapes > 500, "\(shapes) painted pixels beside the card")
    }

    /// Pixels that are not the Light ground.
    private func paintedPixels(_ bitmap: RasterBitmap, columns: Range<Int>, rows: Range<Int>) -> Int {
        let ground = ToyboxThemeHex.light.ground
        let expected = [16, 8, 0].map { Int((ground >> UInt32($0)) & 0xFF) }
        return rows.reduce(0) { total, y in
            total + columns.filter { x in
                let pixel = bitmap.pixel(at: y * bitmap.width + x)
                let channels = [pixel.red, pixel.green, pixel.blue].map(Int.init)
                return zip(channels, expected).contains { abs($0 - $1) > 6 }
            }.count
        }
    }
}

@MainActor
private final class ScreenSwitch: ObservableObject {
    @Published var isShown = true
}

private struct SwitchedScreen: View {
    @ObservedObject var screen: ScreenSwitch
    let rig: MetronomeTestRig

    var body: some View {
        if screen.isShown {
            MetronomeScreen(metronome: rig.metronome, controls: rig.controls)
        } else {
            Color.clear
        }
    }
}
#endif
