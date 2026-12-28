//
//  MetronomeFitTests.swift
//  VirgoTests
//
//  Text only scales on iPad, so this belongs to the suite that CI runs there.
//

#if canImport(UIKit)
import SwiftUI
import Testing
import UIKit
@testable import Virgo

extension ToyboxTypeAccessibilityTests {
    @MainActor
    @Test(
        "the metronome is never wider than the window",
        arguments: [320, 390, 799, 800, 834, 1180] as [CGFloat],
        [DynamicTypeSize.large, .xxxLarge, .accessibility5]
    )
    func metronomeFits(width: CGFloat, textSize: DynamicTypeSize) throws {
        // The regular and the short arrangement.
        for height in [900, 452] as [CGFloat] {
            let rig = MetronomeTestRig(tempo: 200, timeSignature: .fiveFour)
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            defer { window.isHidden = true }
            window.frame = CGRect(x: 0, y: 0, width: width, height: height)
            window.rootViewController = UIHostingController(
                rootView: MetronomeScreen(metronome: rig.metronome, controls: rig.controls)
                    .environment(\.dynamicTypeSize, textSize)
            )
            window.makeKeyAndVisible()
            window.layoutIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))

            let scrollView = try #require(Self.firstScrollView(in: window))
            // Content that is too wide widens the scroll view itself.
            let widest = max(scrollView.bounds.width, scrollView.contentSize.width)
            #expect(widest <= width, "\(width)×\(height)pt, \(textSize): \(widest)pt wide")
        }
    }
}
#endif
