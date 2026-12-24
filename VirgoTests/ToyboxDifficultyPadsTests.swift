// VirgoTests/ToyboxDifficultyPadsTests.swift
import SwiftUI
import Testing
#if os(macOS)
import AppKit
#endif
@testable import Virgo

@Suite("Toybox difficulty pads")
struct ToyboxDifficultyPadsTests {
    // MARK: - Difficulty pads (pure, all platforms)

    @Test("canonical pad order is E M H EX by sortOrder")
    func canonicalPadOrder() {
        let ordered = Difficulty.allCases.sorted { $0.sortOrder < $1.sortOrder }
        #expect(ordered.map { $0.toyboxCode } == ["E", "M", "H", "EX"])
    }

    @Test("summary accessibility label covers empty, bare and leveled availability")
    func summaryAccessibilityLabels() {
        #expect(ToyboxDifficultyPads.summaryAccessibilityLabel(for: [:]) == "Charts: None")
        // Insertion order must not matter — labels render in sortOrder.
        #expect(
            ToyboxDifficultyPads.summaryAccessibilityLabel(for: [.expert: nil, .hard: nil])
                == "Charts: Hard, Expert"
        )
        #expect(
            ToyboxDifficultyPads.summaryAccessibilityLabel(for: [.easy: 30, .hard: 70])
                == "Charts: Easy 30, Hard 70"
        )
    }

#if os(macOS)
    // MARK: - Hosted hit regions (real posted-event dispatch)

    @MainActor
    @Test("compact summary pads are 30pt square, regular ones 38pt")
    func compactSummaryPads() {
        let regular = NSHostingView(rootView: ToyboxDifficultyPads(available: [.expert]))
        let compact = NSHostingView(rootView: ToyboxDifficultyPads(available: [.expert], compact: true))
        #expect(regular.fittingSize == CGSize(width: 38, height: 38))
        #expect(compact.fittingSize == CGSize(width: 30, height: 30))
    }

    /// Mutable hit log shared with component action closures.
    private final class HitLog {
        var hits: [String] = []
    }

    @MainActor
    @Test("press at the pad's 44×44 corner margin invokes onSelect (outside the 38pt visual pad)")
    func padCornerMarginPressInvokesOnSelect() throws {
        let log = HitLog()
        let viewport = CGSize(width: 200, height: 60)
        // Only Easy present: its 44×44 button target spans x [0, 44] with the
        // 38×38 visual pad centered inside (x [3, 41]); no other pad renders.
        let canvas = ToyboxDifficultyPads(
            available: [.easy: nil],
            onSelect: { log.hits.append($0.rawValue) }
        )
        .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)

        try withMountedWindow(of: canvas, viewport: viewport) { window in
            // Self-validation: the pad's center is on the visual pad.
            dispatchClick(at: NSPoint(x: 22, y: 38), in: window)
            #expect(log.hits == ["Easy"], "center click must select Easy; got \(log.hits)")

            // Corner margin: inside the 44×44 target, outside the visual pad.
            log.hits.removeAll()
            dispatchClick(at: NSPoint(x: 2, y: 58), in: window)
            #expect(log.hits == ["Easy"], "corner-margin click must still select Easy; got \(log.hits)")

            // The gap after the present pad and the location of a missing
            // chart stay inert — no pad renders there.
            log.hits.removeAll()
            dispatchClick(at: NSPoint(x: 47, y: 58), in: window)
            dispatchClick(at: NSPoint(x: 172, y: 38), in: window)
            #expect(log.hits.isEmpty, "non-pad clicks must not select; got \(log.hits)")
        }
    }

    // MARK: - Difficulty pad presence and fills

    @MainActor
    @Test("dictionary pads expose only present charts as buttons; set pads expose one summary label")
    func padPresenceExposesButtonsOrSummaryLabel() throws {
        let viewport = CGSize(width: 240, height: 80)
        let interactive = ToyboxDifficultyPads(
            available: [.hard: 8, .expert: 9],
            onSelect: { _ in }
        )
        .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)

        let interactiveDump = hostedAccessibilityLabels(of: interactive, viewport: viewport)
        #expect(
            interactiveDump.labels.count == 2,
            "expected exactly two pad buttons; got \(interactiveDump.labels)"
        )
        #expect(
            Set(interactiveDump.labels) == ["Hard, level 8", "Expert, level 9"],
            "expected only the present charts' pad buttons; got \(interactiveDump.labels)"
        )
        for label in ["Hard, level 8", "Expert, level 9"] {
            let node = try #require(
                hostedAccessibilityNode(of: interactive, viewport: viewport, targetLabel: label),
                "missing pad button “\(label)”"
            )
            #expect(
                node.role == "AXButton",
                "\(label) must expose a button role; got \(node.role ?? "nil")"
            )
        }

        let summary = ToyboxDifficultyPads(available: [.hard, .expert])
            .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)
        let summaryDump = hostedAccessibilityLabels(of: summary, viewport: viewport)
        #expect(
            summaryDump.labels == ["Charts: Hard, Expert"],
            "set initializer must expose one summary element; got \(summaryDump.labels)"
        )
    }

    @MainActor
    @Test("present pads fill with their level candy in light and dark")
    func padFillsUseLevelCandy() throws {
        let viewport = CGSize(width: 240, height: 80)
        let canvas = ToyboxDifficultyPads(available: [.easy, .medium, .hard, .expert])
            .padding(20)
            .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)
            .toyboxSurface()
        let ordered: [Difficulty] = [.easy, .medium, .hard, .expert]

        for (scheme, schemeLabel) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let bitmap = try rasterizeHostedView(canvas, size: viewport, colorScheme: scheme)
            for (index, difficulty) in ordered.enumerated() {
                // 38pt pads, 6pt spacing, 20pt padding: centre at (39 + 44i, 39).
                // The 3×3pt patch sits 13pt above centre, clear of the letter
                // (its crossbar is at centre) and the 11pt corner arcs.
                let centerX = 20 + 19 + index * 44
                let centerY = 20 + 19
                expectCandyPatch(
                    bitmap,
                    centerX: centerX,
                    centerY: centerY - 13,
                    hex: difficulty.toyboxCandy.hex,
                    label: "\(schemeLabel) \(difficulty.toyboxCandy)"
                )
            }
        }
    }
#endif // os(macOS)
}

#if os(macOS)
// MARK: - Pixel comparison helpers (file-private)

/// Asserts the mean colour of a 3×3pt patch centred on `(centerX, centerY)`
/// matches `hex` within ±2 per channel.
private func expectCandyPatch(
    _ bitmap: RasterBitmap,
    centerX: Int,
    centerY: Int,
    hex: UInt32,
    label: String
) {
    var red = 0.0
    var green = 0.0
    var blue = 0.0
    for dy in -1...1 {
        for dx in -1...1 {
            let pixel = bitmap.pixel(at: (centerY + dy) * bitmap.width + (centerX + dx))
            red += Double(pixel.red)
            green += Double(pixel.green)
            blue += Double(pixel.blue)
        }
    }
    let expected = rasterPixel(hex: hex)
    let redDelta = abs(red / 9 - Double(expected.red))
    let greenDelta = abs(green / 9 - Double(expected.green))
    let blueDelta = abs(blue / 9 - Double(expected.blue))
    #expect(
        redDelta <= 2 && greenDelta <= 2 && blueDelta <= 2,
        "\(label): avg rgb(\(red / 9), \(green / 9), \(blue / 9)), expected #\(String(hex, radix: 16))"
    )
}
#endif
