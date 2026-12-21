//
//  GameplayJudgmentAnnotationClearanceTests.swift
//  VirgoTests
//
//  HPA-1018 review — judgment clearance covers app-owned annotations.
//

import Testing
import CoreGraphics
import DrumNotation
@testable import Virgo

@Suite("Gameplay judgment annotation clearance", .serialized)
struct GameplayJudgmentAnnotationClearanceTests {
    private let pillSize = CGSize(width: 76, height: GameplayJudgmentPopGeometry.height)

    @Test("a swing feel mark participates in first-row judgment clearance")
    func swingFeelMarkParticipatesInJudgmentClearance() throws {
        let notes = [0, 240, 480, 720].enumerated().map { index, tick in
            layoutNote(id: index + 1, tick: tick, noteType: .bass)
        }
        let (engraving, presentation) = try prepared(
            notes: notes,
            support: .supported,
            feel: .swing
        )
        let mark = try #require(presentation.annotations.feelMarks.first)
        try assertAnnotationClearsJudgment(
            annotation: AnnotationUnderTest(
                name: "swing feel mark",
                center: mark.position,
                size: mark.size,
                rowIndex: mark.rowIndex
            ),
            engraving: engraving,
            presentation: presentation
        )
    }

    @Test("a rhythm warning participates in first-row judgment clearance")
    func rhythmWarningParticipatesInJudgmentClearance() throws {
        let notes = [
            layoutNote(id: 11, tick: 0, noteType: .snare),
            layoutNote(id: 12, tick: 495, noteType: .snare)
        ]
        let (engraving, presentation) = try prepared(
            notes: notes,
            support: .warning([.indeterminateTerminalDuration]),
            feel: .straight
        )
        let warning = try #require(presentation.annotations.rhythmWarnings.first)
        try assertAnnotationClearsJudgment(
            annotation: AnnotationUnderTest(
                name: "rhythm warning",
                center: warning.position,
                size: warning.size,
                rowIndex: try #require(warning.rowIndex)
            ),
            engraving: engraving,
            presentation: presentation
        )
    }

    private func assertAnnotationClearsJudgment(
        annotation: AnnotationUnderTest,
        engraving: EngravedNotation,
        presentation: GameplayNotationPresentation
    ) throws {
        let firstHead = try #require(
            engraving.noteHeads.filter { $0.rowIndex == annotation.rowIndex }
                .min { $0.position.x < $1.position.x }
        )
        let pillLeading = GameplayJudgmentPopGeometry.leadingX(
            playheadX: firstHead.position.x,
            pillWidth: pillSize.width,
            contentWidth: engraving.contentWidth
        )
        try assertEngravingOnlyOverlap(
            annotation: annotation,
            engraving: engraving,
            pillLeading: pillLeading
        )

        let install = GameplayNotationInstall(engraving: engraving, presentation: presentation)
        let cachedRowInk = try #require(install.rowInkRectsByRow[annotation.rowIndex])
        #expect(
            cachedRowInk.contains(annotation.rect),
            "install cache does not contain the \(annotation.name) frame \(annotation.rect)"
        )
        let pill = pillFrame(
            leading: pillLeading,
            engraving: engraving,
            rowIndex: annotation.rowIndex,
            rowInkRects: cachedRowInk
        )
        #expect(
            !pill.intersects(annotation.rect),
            "judgment pill \(pill) still covers the \(annotation.name) \(annotation.rect)"
        )
    }

    /// Pins the fixture to the reviewer's repro: without annotation bounds in
    /// the collision cache, the first-beat pill must overlap the annotation.
    private func assertEngravingOnlyOverlap(
        annotation: AnnotationUnderTest,
        engraving: EngravedNotation,
        pillLeading: CGFloat
    ) throws {
        let engravingOnlyPill = pillFrame(
            leading: pillLeading,
            engraving: engraving,
            rowIndex: annotation.rowIndex,
            rowInkRects: GameplayJudgmentPopGeometry.rowInkRects(
                in: engraving,
                rowIndex: annotation.rowIndex
            )
        )
        #expect(
            engravingOnlyPill.intersects(annotation.rect),
            "fixture must reproduce the \(annotation.name) overlap before annotation clearance"
        )
        #expect(
            engravingOnlyPill.maxX > annotation.rect.minX && engravingOnlyPill.minX < annotation.rect.maxX,
            "fixture pill must horizontally overlap the \(annotation.name)"
        )
    }

    private func pillFrame(
        leading: CGFloat,
        engraving: EngravedNotation,
        rowIndex: Int,
        rowInkRects: [CGRect]
    ) -> CGRect {
        let top = GameplayJudgmentPopGeometry.topY(
            GameplayJudgmentPopGeometry.PlacementInput(
                pillSize: pillSize,
                fallbackStaffTop: engraving.row(at: rowIndex)?.staffLineYs.last ?? 0,
                contentHeight: engraving.contentHeight,
                rowInkRects: rowInkRects,
                visibleVerticalRange: nil
            )
        )
        return CGRect(x: leading, y: top, width: pillSize.width, height: pillSize.height)
    }

    private struct AnnotationUnderTest {
        let name: String
        let center: CGPoint
        let size: CGSize
        let rowIndex: Int

        var rect: CGRect {
            CGRect(
                x: center.x - size.width / 2,
                y: center.y - size.height / 2,
                width: size.width,
                height: size.height
            )
        }
    }

    private func prepared(
        notes: [RhythmLayoutNote],
        support: RhythmEngravingSupport,
        feel: RhythmicFeel
    ) throws -> (engraving: EngravedNotation, presentation: GameplayNotationPresentation) {
        let snapshot = try RhythmLayoutSnapshot(
            ticksPerWholeNote: 960,
            measures: [measure(support: support)],
            notes: notes,
            controls: [],
            rests: [],
            feel: feel
        )
        let prepared = GameplayNotationPreparer.prepare(GameplayNotationPreparationRequest(
            snapshot: snapshot,
            minimumMeasureCount: 1,
            style: .gameplayDefault,
            notePositionOverrides: [:]
        ))
        guard case let .ready(engraving, presentation) = prepared else {
            Issue.record("Expected .ready, got \(prepared)")
            throw PreparationNotReady()
        }
        return (engraving, presentation)
    }

    private struct PreparationNotReady: Error {}

    private func measure(support: RhythmEngravingSupport) -> RhythmMeasure {
        RhythmMeasure(
            measureIndex: 0,
            startTick: 0,
            durationTicks: 960,
            timeSignature: .fourFour,
            beatGroups: (0..<4).map { index in
                RhythmBeatGroup(
                    groupIndex: index,
                    startTick: index * 240,
                    durationTicks: 240,
                    isResidual: false
                )
            },
            engravingSupport: support
        )
    }

    private func layoutNote(id: Int, tick: Int, noteType: NoteType) -> RhythmLayoutNote {
        RhythmLayoutNote(
            eventID: RhythmEventID(rawValue: id),
            sourceLaneID: noteType == .bass ? "13" : "1A",
            sourceChipID: "chip-\(id)",
            noteType: noteType,
            position: RhythmEventPosition(measureIndex: 0, localTick: tick, absoluteTick: tick),
            durationTicks: 240,
            rhythm: NotationRhythm(baseInterval: .quarter),
            tupletID: nil
        )
    }
}
