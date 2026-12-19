//
//  GameplayHeaderTestSupport.swift
//  VirgoTests
//

import SwiftUI
import Testing
@testable import Virgo

/// The 390pt split view minus the production root's 28pt horizontal margins
/// on each side: the width the header actually receives in compact gameplay.
let compactHeaderContentWidth: CGFloat = 390 - 2 * GameplaySheetMetrics.horizontalMargin

func assertNoHeaderTransportControls(in identifiers: [String]) {
    #expect(!identifiers.contains("gameplayHeaderPlayPauseButton"))
    #expect(!identifiers.contains("gameplayHeaderRestartButton"))
}

#if os(macOS)
@MainActor
func assertCompactHeaderFrames<Header: View>(
    vm: GameplayViewModel,
    header: Header
) throws {
    try assertCompactHeaderActiveFrames(vm: vm, header: header)
    try assertCompactHeaderBreakFrames(vm: vm, header: header)
}

@MainActor
func assertCompactHeaderActiveFrames<Header: View>(
    vm: GameplayViewModel,
    header: Header
) {
    let active = hostedAccessibilityFramesAndWindow(
        of: header,
        viewport: CGSize(width: compactHeaderContentWidth, height: 320)
    )
    let snapshot = vm.liveScoreSnapshot
    assertHeaderFramesContained(
        active,
        requiredLabels: [
            "Go back", "Unknown Song by Unknown Artist", "Medium 50", "120 BPM",
            "Score, \(snapshot.score.formatted())",
            "Accuracy, \(snapshot.hitAccuracyPercentText)",
            "Timing, \(snapshot.timingQualityPercentText)"
        ],
        context: "active combo at 334pt content width (390pt split view)",
        checkEveryFrame: false
    )
    // The active sticker tilts -3°, so its rotated AX bounds overhang the
    // header's layout box by ~2pt; only its presence is asserted here.
    #expect(active.frames.contains { $0.label == "1× Combo" })
    let identifiers = active.frames.map(\.identifier)
    #expect(identifiers.contains("gameplayBackButton"))
    assertNoHeaderTransportControls(in: identifiers)
}

@MainActor
func assertCompactHeaderBreakFrames<Header: View>(
    vm: GameplayViewModel,
    header: Header
) throws {
    // Miss after a hit breaks the combo; the sticker stays visible on its own row.
    let nextNote = try #require(vm.cachedNotes.dropFirst().first)
    vm.recordHit(result: NoteMatchResult(
        hitInput: InputHit(drumType: .kick, velocity: 1.0, timestamp: Date()),
        matchedNote: nextNote,
        timingAccuracy: .miss,
        measureNumber: nextNote.measureNumber,
        measureOffset: nextNote.measureOffset,
        timingError: 0.0
    ))
    let broken = hostedAccessibilityFramesAndWindow(
        of: header,
        viewport: CGSize(width: compactHeaderContentWidth, height: 360)
    )
    let snapshot = vm.liveScoreSnapshot
    assertHeaderFramesContained(
        broken,
        requiredLabels: [
            "Go back", "Unknown Song by Unknown Artist", "Medium 50", "120 BPM",
            "Score, \(snapshot.score.formatted())",
            "Accuracy, \(snapshot.hitAccuracyPercentText)",
            "Timing, \(snapshot.timingQualityPercentText)",
            "0× Combo break"
        ],
        context: "combo break at 334pt content width (390pt split view)"
    )
    let sticker = try #require(broken.frames.first { $0.label == "0× Combo break" }?.frame)
    let tileFrames = broken.frames.filter {
        $0.label.hasPrefix("Score, ")
            || $0.label.hasPrefix("Accuracy, ")
            || $0.label.hasPrefix("Timing, ")
    }
    #expect(tileFrames.count == 3)
    for tile in tileFrames {
        #expect(
            sticker.maxY <= tile.frame.minY + 1,
            "Combo break sticker must wrap below the tiles at 334pt; sticker \(sticker), tile \(tile.frame)"
        )
    }
    assertNoHeaderTransportControls(in: broken.frames.map(\.identifier))
}

@MainActor
func assertHeaderFramesContained(
    _ result: (frames: [HostedAccessibilityElementFrameInfo], windowFrame: CGRect),
    requiredLabels: [String],
    context: String,
    checkEveryFrame: Bool = true
) {
    let windowFrame = result.windowFrame
    let labels = result.frames.map(\.label)
    for label in requiredLabels {
        guard let element = result.frames.first(where: { $0.label == label }) else {
            Issue.record("\(context): missing header element '\(label)'; got \(labels)")
            continue
        }
        let frame = element.frame
        #expect(
            frame.width > 0 && frame.height > 0
                && frame.minX >= windowFrame.minX - 1 && frame.maxX <= windowFrame.maxX + 1
                && frame.minY >= windowFrame.minY - 1 && frame.maxY <= windowFrame.maxY + 1,
            "\(context): '\(label)' frame \(frame) escapes viewport \(windowFrame) or is empty"
        )
    }
    guard checkEveryFrame else { return }
    for element in result.frames {
        let frame = element.frame
        #expect(
            frame.width > 0 && frame.height > 0
                && frame.minX >= windowFrame.minX - 1 && frame.maxX <= windowFrame.maxX + 1
                && frame.minY >= windowFrame.minY - 1 && frame.maxY <= windowFrame.maxY + 1,
            "\(context): '\(element.label)' frame \(frame) escapes viewport \(windowFrame) or is empty"
        )
    }
}
#endif
