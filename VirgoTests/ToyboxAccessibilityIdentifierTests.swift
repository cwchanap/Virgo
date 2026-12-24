//
//  ToyboxAccessibilityIdentifierTests.swift
//  VirgoTests
//
//  Identifiers a screen can hand to Toybox controls so they land on the control
//  itself, and the preview ring's ready-made BPM text.
//

#if os(macOS)
import SwiftUI
import Testing
@testable import Virgo

@Suite("Toybox control identifiers", .serialized)
@MainActor
struct ToyboxAccessibilityIdentifierTests {
    @Test("a segment carries its identifier on the segment button")
    func segmentIdentifier() throws {
        let viewport = CGSize(width: 320, height: 100)
        let control = ToyboxSegmentedControl(
            selection: .constant("downloaded"),
            options: [
                ToyboxSegmentOption(
                    value: "downloaded",
                    label: "Downloaded 2",
                    accessibilityIdentifier: "songsSource.downloaded"
                ),
                ToyboxSegmentOption(value: "server", label: "Server 3")
            ]
        )
        .frame(width: viewport.width, height: viewport.height)

        let node = try #require(
            hostedAccessibilityNode(of: control, viewport: viewport, targetLabel: "Downloaded 2")
        )
        #expect(node.identifier == "songsSource.downloaded")
    }

    @Test(
        "the preview button takes its identifier and shows the chart's BPM text",
        arguments: [140.6, 1e20]
    )
    func previewButtonIdentifierAndBPMText(bpm: Double) throws {
        let viewport = CGSize(width: 200, height: 200)
        let text = PracticeSettingsService.roundedBPMText(bpm)
        let ring = ToyboxDrumRing(
            bpmText: text,
            tint: .tomato,
            preview: ToyboxPreviewAction(
                state: .idle,
                accessibilityLabel: "Preview of Thunder Beat",
                accessibilityIdentifier: "songPreview",
                action: {}
            )
        )
        .frame(width: viewport.width, height: viewport.height)

        let node = try #require(
            hostedAccessibilityNode(of: ring, viewport: viewport, targetLabel: "Preview of Thunder Beat")
        )
        #expect(node.identifier == "songPreview")
        #expect(node.value == "\(text) BPM")
    }
}
#endif
