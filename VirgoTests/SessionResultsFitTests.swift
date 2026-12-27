//
//  SessionResultsFitTests.swift
//  VirgoTests
//
//  Text only scales on iPad, so this belongs to the suite that CI runs there.
//

#if canImport(UIKit)
import SwiftUI
import Testing
import UIKit
@testable import Virgo

enum SessionResultsFitRun: CaseIterable {
    case newBest, slowed, notSaved, noHits, fourDigitCounts, longContent

    var content: SessionResultsContent {
        switch self {
        case .newBest: return .sample(outcome: .newBest(previousBest: 80_000))
        case .slowed: return .sample(speed: 0.75, outcome: .practice(best: 80_000, saved: true))
        case .notSaved: return .sample(outcome: .standard(best: 80_000, saved: false))
        case .noHits:
            var engine = ScoreEngine()
            (0..<412).forEach { _ in engine.processMissedNote() }
            return .sample(engine: engine, outcome: .standard(best: 80_000, saved: true))
        case .fourDigitCounts:
            return .sample(engine: Self.longRun, speed: 0.75, outcome: .practice(best: 80_000, saved: true))
        case .longContent:
            return .sample(
                engine: Self.longRun,
                title: String(repeating: "A very long song title ", count: 6),
                artist: String(repeating: "and a long artist ", count: 6),
                outcome: .newBest(previousBest: 1_128_450)
            )
        }
    }

    /// 2,050 early and 2,050 late hits.
    private static let longRun: ScoreEngine = {
        var engine = ScoreEngine()
        (0..<4_100).forEach { engine.processHit(accuracy: .perfect, timingError: $0.isMultiple(of: 2) ? -8 : 10) }
        return engine
    }()
}

extension ToyboxTypeAccessibilityTests {
    @MainActor
    @Test(
        "session results are never wider than the window",
        arguments: [320, 390, 699, 700, 834, 999, 1000, 1210] as [CGFloat],
        [DynamicTypeSize.large, .xxxLarge, .accessibility5]
    )
    func sessionResultsFit(width: CGFloat, textSize: DynamicTypeSize) throws {
        for run in SessionResultsFitRun.allCases {
            let window = try Self.sessionResultsWindow(run.content, CGSize(width: width, height: 900), textSize)
            defer { window.isHidden = true }
            let scrollView = try #require(Self.firstScrollView(in: window))
            // Content that is too wide widens the scroll view itself.
            let widest = max(scrollView.bounds.width, scrollView.contentSize.width)
            #expect(widest <= width, "\(run) at \(width)pt, \(textSize): \(widest)pt wide")
        }
    }

    @MainActor
    static func sessionResultsWindow(
        _ content: SessionResultsContent,
        _ size: CGSize,
        _ textSize: DynamicTypeSize
    ) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = UIHostingController(
            rootView: SessionResultsView(content: content, onPlayAgain: {}, onDone: {})
                .environment(\.dynamicTypeSize, textSize)
        )
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        return window
    }

    @MainActor
    static func firstScrollView(in view: UIView) -> UIScrollView? {
        view as? UIScrollView ?? view.subviews.lazy.compactMap { firstScrollView(in: $0) }.first
    }
}
#endif
