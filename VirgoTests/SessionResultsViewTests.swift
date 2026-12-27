//
//  SessionResultsViewTests.swift
//  VirgoTests
//
//  Hosted checks and renders of the results screen on its own.
//

#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import Virgo

@Suite("Session results screen", .serialized)
@MainActor
struct SessionResultsViewTests {
    private static let previousBest = 80_000

    private enum Board: String, CaseIterable {
        case newBest, slowed, notSaved, noHits

        @MainActor var content: SessionResultsContent {
            switch self {
            case .newBest: return .sample(outcome: .newBest(previousBest: previousBest))
            case .slowed: return .sample(speed: 0.75, outcome: .practice(best: previousBest, saved: true))
            case .notSaved: return .sample(outcome: .standard(best: previousBest, saved: false))
            case .noHits:
                var engine = ScoreEngine()
                (0..<412).forEach { _ in engine.processMissedNote() }
                return .sample(engine: engine, outcome: .standard(best: previousBest, saved: true))
            }
        }
    }

    private func session(_ content: SessionResultsContent, _ size: CGSize) -> HostedAccessibilitySession {
        HostedAccessibilitySession(
            of: SessionResultsView(content: content, onPlayAgain: {}, onDone: {}), viewport: size
        )
    }

    private func texts(_ frames: [HostedAccessibilityElementFrameInfo]) -> [String] {
        frames.map { $0.label.isEmpty ? $0.value : $0.label }
    }

    private func snapshot(_ session: HostedAccessibilitySession, _ name: String) throws {
        for (scheme, suffix) in [(ColorScheme.light, "light"), (.dark, "dark")] {
            try session.snapshot(to: sessionResultsArtifact("\(name)-\(suffix)"), colorScheme: scheme)
        }
    }

    /// Both buttons are fully inside the window, and nothing is wider than it.
    private func expectFits(_ session: HostedAccessibilitySession, _ comment: Comment) throws {
        let window = session.hostingWindowFrame.insetBy(dx: -0.5, dy: -0.5)
        let frames = session.frames().filter { $0.frame.width > 0 }
        for label in ["Done", "Play again"] {
            let button = try #require(frames.first { $0.label == label }, comment)
            #expect(window.contains(button.frame), comment)
            #expect(button.frame.height >= 44, comment)
        }
        for element in frames {
            #expect(element.frame.minX >= window.minX && element.frame.maxX <= window.maxX, comment)
        }
    }

    @Test("the sample run beats the best it is shown with")
    func sampleBeatsItsPreviousBest() {
        #expect(SessionResultsContent.sample(outcome: .newBest(previousBest: nil)).score.score > Self.previousBest)
    }

    @Test("every state fits every board width", arguments: [
        CGSize(width: 1280, height: 832), CGSize(width: 834, height: 1194), CGSize(width: 390, height: 844)
    ])
    func boards(size: CGSize) throws {
        for board in Board.allCases {
            let session = session(board.content, size)
            defer { session.close() }
            let name = "session-results-\(board.rawValue)-\(Int(size.width))"
            try expectFits(session, Comment(rawValue: name))
            let texts = texts(session.frames())
            #expect(texts.contains("Score not saved") == (board == .notSaved), Comment(rawValue: "\(texts)"))
            #expect(texts.contains { $0.localizedCaseInsensitiveContains("New high score") } == (board == .newBest))
            #expect(texts.contains("Practice run · best stays \(Self.previousBest.formatted())") == (board == .slowed))
            try snapshot(session, name)
        }
    }

    @Test("tight windows scroll and keep both buttons visible", arguments: [
        CGSize(width: 1024, height: 700), CGSize(width: 320, height: 480)
    ])
    func tightWindows(size: CGSize) throws {
        let session = session(Board.notSaved.content, size)
        defer { session.close() }
        try expectFits(session, "\(size)")
        let geometry = try #require(session.scrollGeometry())
        #expect(geometry.contentHeight > geometry.viewportHeight)
        try snapshot(session, "session-results-tight-\(Int(size.width))")
        let end = geometry.contentHeight - geometry.viewportHeight
        #expect(abs((session.scrollTo(y: end) ?? 0) - end) < 1)
        try snapshot(session, "session-results-tight-\(Int(size.width))-end")
    }

    @Test("a large window centres the content at its largest size")
    func largeWindow() throws {
        let session = session(Board.newBest.content, CGSize(width: 1920, height: 1080))
        defer { session.close() }
        try expectFits(session, "1920")
        let window = session.hostingWindowFrame
        let frames = session.frames()
        let ring = try #require(frames.first { $0.label.hasPrefix("Accuracy,") }).frame
        let timing = try #require(frames.first { $0.label.hasPrefix("Timing, 8") }).frame
        #expect(ring.minX > window.minX + 280)
        #expect(abs(timing.maxX - (window.midX + 680)) < 8)
        try snapshot(session, "session-results-1920")
    }

    @Test("long names and a seven-digit score stay in their cards", arguments: [390, 1280])
    func longContent(width: Int) throws {
        var engine = ScoreEngine()
        (0..<4_100).forEach { _ in engine.processHit(accuracy: .perfect, timingError: 3) }
        let content = SessionResultsContent.sample(
            engine: engine,
            title: String(repeating: "A very long song title ", count: 6),
            artist: String(repeating: "and a long artist ", count: 6),
            outcome: .newBest(previousBest: 1_128_450)
        )
        #expect(content.score.score >= 1_000_000)
        let session = session(content, CGSize(width: width, height: 844))
        defer { session.close() }
        try expectFits(session, "\(width)")
        try snapshot(session, "session-results-long-\(width)")
    }

    @Test("every number reads with its name, once")
    func accessibility() throws {
        let session = session(Board.newBest.content, CGSize(width: 1280, height: 832))
        defer { session.close() }
        let labels = texts(session.frames())
        for sentence in [
            "Results", "Thunder Beat · Rock Masters", "Medium 50", "100% speed",
            "Accuracy, 98%", "Previous best \(Self.previousBest.formatted())",
            "Perfect, 318 of 412 notes", "Great, 71 of 412 notes", "Good, 15 of 412 notes", "Miss, 8 of 412 notes",
            "Timing, 8 ms late on average. Early 176 hits, late 226 hits",
            "Max combo, 212×", "Timing, 93%"
        ] {
            #expect(labels.filter { $0 == sentence }.count == 1, "\(sentence) in \(labels)")
        }
    }
}

/// Honors `TOYBOX_ARTIFACT_DIR`, like the other Toybox render tests.
func sessionResultsArtifact(_ name: String) -> URL {
    let custom = ProcessInfo.processInfo.environment["TOYBOX_ARTIFACT_DIR"] ?? ""
    let directory = custom.isEmpty
        ? FileManager.default.temporaryDirectory.appendingPathComponent("toybox-artifacts")
        : URL(fileURLWithPath: custom, isDirectory: true)
    return directory.appendingPathComponent("\(name).png")
}
#endif
