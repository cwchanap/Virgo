//
//  ScoresFitTests.swift
//  VirgoTests
//
//  Text only scales on iPad, so this belongs to the suite that CI runs there.
//

#if canImport(UIKit)
import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import Virgo

extension ToyboxTypeAccessibilityTests {
    private struct ScoresState {
        let name: String
        let songs: [Song]
        var selection = ScoresSelection()
    }

    private struct ScoresHost: View {
        let songs: [Song]
        @State var selection: ScoresSelection

        var body: some View {
            ScoresView(
                songs: songs,
                selection: $selection,
                audioPlaybackService: AudioPlaybackService(startPlayback: { _ in false }),
                onPlay: { _ in },
                onPickBeat: {}
            )
        }
    }

    @MainActor
    @Test(
        "Scores is never wider than the window, neither its list nor its detail",
        arguments: [320, 390, 799, 800, 834, 1180] as [CGFloat],
        [DynamicTypeSize.large, .xxxLarge, .accessibility5]
    )
    func scoresFit(width: CGFloat, textSize: DynamicTypeSize) throws {
        let context = try ScoresFixtures.makeContext()
        let long = try ScoresFixtures.insertSong(
            "Progressive Complex With a Long Title",
            charts: [
                .init(.easy, 30), .init(.medium, 50), .init(.hard, 70),
                .init(.expert, 99, [
                    .init(score: 9_876_543, combo: 9_999, accuracy: 100), .init(score: 8_765_432, atFullSpeed: false)
                ])
            ],
            into: context
        )
        let withoutAttempts = try ScoresFixtures.insertSong("Latin Rhythm", charts: [.init(.hard, 70)], into: context)

        let states = [
            ScoresState(name: "list", songs: [long, withoutAttempts]),
            ScoresState(
                name: "attempts", songs: [long],
                selection: ScoresSelection(songID: long.persistentModelID, showsDetail: true)
            ),
            ScoresState(
                name: "no attempts", songs: [long, withoutAttempts],
                selection: ScoresSelection(songID: withoutAttempts.persistentModelID, showsDetail: true)
            ),
            ScoresState(name: "no scores", songs: [withoutAttempts])
        ]
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for state in states {
            let window = UIWindow(windowScene: scene)
            defer { window.isHidden = true }
            window.frame = CGRect(x: 0, y: 0, width: width, height: 900)
            window.rootViewController = UIHostingController(
                rootView: ScoresHost(songs: state.songs, selection: state.selection)
                    .environment(\.dynamicTypeSize, textSize)
            )
            window.makeKeyAndVisible()
            window.layoutIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))

            let scrollViews = Self.scrollViews(in: window)
            // The list stays mounted behind a narrow detail, so only the count proves that the detail is there.
            let showsDetail = state.selection.showsDetail || (state.name == "list" && width >= 800)
            #expect(scrollViews.count == (showsDetail ? 2 : 1), "\(state.name) at \(width)pt, \(textSize)")
            #expect(scrollViews.allSatisfy { $0.contentSize.height > 50 }, "\(state.name) has an empty column")
            for scrollView in scrollViews {
                // Content that is too wide widens the scroll view itself.
                let frame = scrollView.convert(scrollView.bounds, to: window)
                let content = scrollView.contentSize.width
                #expect(
                    frame.minX >= -0.5 && frame.maxX <= width + 0.5 && content <= scrollView.bounds.width + 0.5,
                    "\(state.name) at \(width)pt, \(textSize): \(frame), content \(content)pt wide"
                )
            }
        }
    }

    @MainActor
    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        view.subviews.flatMap { subview in
            [subview as? UIScrollView].compactMap { $0 } + scrollViews(in: subview)
        }
    }
}
#endif
