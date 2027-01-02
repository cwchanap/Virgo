//
//  DrumStaffEditorTests.swift
//  VirgoTests
//
//  The drum notation editor: where its staves and drums are, and what a move does.
//

import DrumNotation
import SwiftUI
import Testing
@testable import Virgo

@Suite("Drum staff editor")
@MainActor
struct DrumStaffEditorTests {
    typealias Position = GameplayLayout.NotePosition

    private let wide = DrumStaffGeometry(width: 790, height: 405)
    private let narrow = DrumStaffGeometry(width: 352, height: 624)

    // MARK: - Geometry

    @Test("Ten drums share one staff from 560pt with its outline, and two staves of five below")
    func staves() {
        #expect(DrumStaffGeometry(width: 554, height: 405).staves.map(\.count) == [10])
        #expect(DrumStaffGeometry(width: 553, height: 405).staves.map(\.count) == [5, 5])
        #expect(Set(wide.staves.flatMap { $0 }) == Set(DrumType.allCases))
        #expect(narrow.staves.flatMap { $0 } == wide.staves.flatMap { $0 })
    }

    @Test("The editor is as high as its space, with lines 14 to 30pt apart")
    func lineSpacing() {
        #expect(abs(wide.lineSpacing - 27.9) < 0.01)
        #expect(abs(wide.height - 405) < 0.01)
        #expect(abs(narrow.lineSpacing - 19.8) < 0.01)
        #expect(abs(narrow.height - 624) < 0.01)
        // The default Mac window.
        #expect(abs(DrumStaffGeometry(width: 644, height: 257).lineSpacing - 14.3) < 0.01)

        for width in [282, 352, 458, 644, 790] as [CGFloat] {
            let heights = DrumStaffGeometry.heights(width: width, textScale: 1)
            #expect(DrumStaffGeometry(width: width, height: heights.lowerBound).lineSpacing == 14)
            #expect(DrumStaffGeometry(width: width, height: heights.upperBound).lineSpacing == 30)
            #expect(DrumStaffGeometry(width: width, height: 10).height == heights.lowerBound)
        }
    }

    @Test("Two staves get the large pictures and names from columns of 64pt")
    func pictureAndNameSize() {
        for width in [384, 390, 405] as [CGFloat] {
            let geometry = DrumStaffGeometry(width: width, height: 624)
            #expect(geometry.columnWidth >= 64)
            #expect(geometry.pictureSize == 40 && geometry.nameSize == 13, "\(width)pt")
        }
        for geometry in [narrow, DrumStaffGeometry(width: 383, height: 624)] {
            #expect(geometry.pictureSize == 32 && geometry.nameSize == 12, "\(geometry.width)pt")
        }
    }

    @Test("Drums can be moved up to three ledger lines above and below the staff")
    func offeredPositions() {
        #expect(DrumStaffGeometry.positions.first == .aboveLine7)
        #expect(DrumStaffGeometry.positions.last == .belowLine3)
        #expect(DrumStaffGeometry.positions.count == 16)
        for drum in DrumType.allCases {
            #expect(DrumStaffGeometry.positions.contains(drum.notePosition))
        }
    }

    @Test("Every drum has its own touch area of at least 44 by 44pt inside the staff")
    func touchAreas() {
        for width in [282, 352, 390, 458, 554, 644, 790, 1000] as [CGFloat] {
            let geometry = DrumStaffGeometry(width: width, height: 10)
            for position in DrumStaffGeometry.positions {
                let areas = DrumType.allCases.map { geometry.touchArea(of: $0, at: position) }
                for (index, area) in areas.enumerated() {
                    #expect(area.width >= 43.99 && area.height >= 44, "\(width)pt")
                    #expect(area.minX >= 0 && area.maxX <= width && area.minY >= 0 && area.maxY <= geometry.height)
                    for other in areas[..<index] {
                        #expect(!area.insetBy(dx: 0.01, dy: 0.01).intersects(other))
                    }
                }
            }
        }
    }

    @Test("Ledger lines reach from the staff to the drum")
    func ledgerLines() {
        #expect(wide.ledgerLines(of: .snare, at: .line3).isEmpty)
        #expect(wide.ledgerLines(of: .snare, at: .line5).isEmpty)
        #expect(wide.ledgerLines(of: .snare, at: .spaceBetweenLine1AndBelow).isEmpty)
        for drum in [DrumType.snare, .crash] {
            for geometry in [wide, narrow] {
                let above = geometry.ledgerLines(of: drum, at: .aboveLine6)
                #expect(above.count == 2 && above.last == geometry.noteCenter(of: drum, at: .aboveLine6).y)
                let below = geometry.ledgerLines(of: drum, at: .belowLine3)
                #expect(below.count == 3 && below.last == geometry.noteCenter(of: drum, at: .belowLine3).y)
            }
        }
    }

    // MARK: - Same staff as gameplay

    private func engravedHead(
        of drum: DrumType, at position: Position
    ) throws -> (linesAboveBottomLine: CGFloat, style: PercussionNoteheadStyle) {
        let noteType = try #require(DrumNotationCatalog.defaultDefinition(for: drum)).noteType
        let support = NotationSnapshotTestSupport()
        let engraved = try support.requireEngraved(support.prepare(
            notes: [Note(interval: .quarter, noteType: noteType, measureNumber: 1, measureOffset: 0)],
            notePositionOverrides: [drum: position]
        ))
        let head = try #require(engraved.noteHeads.first)
        let staffSpace = engraved.style.formatting.staffSpace
        let bottomLine = engraved.rows[head.rowIndex].staffCenterY + 2 * staffSpace
        return ((bottomLine - head.position.y) / staffSpace, head.noteheadStyle)
    }

    @Test("Every position is as far from the bottom line as the engraved note, with the same head")
    func sameStaffAsGameplay() throws {
        for position in DrumStaffGeometry.positions {
            for drum in DrumType.allCases {
                let engraved = try engravedHead(of: drum, at: position)
                for geometry in [wide, narrow] {
                    let stave = try #require(geometry.staves.firstIndex { $0.contains(drum) })
                    let bottomLine = geometry.lines(ofStave: stave)[0]
                    let drawn = (bottomLine - geometry.noteCenter(of: drum, at: position).y) / geometry.lineSpacing
                    #expect(abs(drawn - engraved.linesAboveBottomLine) < 0.001, "\(drum) at \(position)")
                }
                #expect(drum.noteheadStyle == engraved.style)
            }
        }
    }

    @Test("A saved position, read by gameplay's loader, puts the engraved note on that line")
    func savedPositionReachesGameplay() throws {
        let (userDefaults, suite) = TestUserDefaults.makeIsolated()
        defer { userDefaults.removePersistentDomain(forName: suite) }
        DrumNotationSettingsManager(userDefaults: userDefaults).setNotePosition(.spaceBetween3And4, for: .snare)

        let loaded = DrumNotationSettingsManager.loadPositions(from: userDefaults)
        let head = try engravedHead(of: .snare, at: try #require(loaded[.snare]))
        // The bottom line is the first one, so the third space is two and a half lines above it.
        #expect(abs(head.linesAboveBottomLine - 2.5) < 0.001)
    }

    // MARK: - Moving

    /// An editor over a real setting, driven through its gesture's callbacks.
    private final class Bench {
        let settings: DrumNotationSettingsManager
        let userDefaults: UserDefaults
        private let suite: String
        var move: DrumStaffMove?
        private(set) var saves = 0

        init() {
            (userDefaults, suite) = TestUserDefaults.makeIsolated()
            settings = DrumNotationSettingsManager(userDefaults: userDefaults)
        }

        deinit { userDefaults.removePersistentDomain(forName: suite) }

        var editor: DrumStaffEditor {
            DrumStaffEditor(
                width: 796,
                position: settings.getNotePosition,
                move: Binding(get: { self.move }, set: { self.move = $0 }),
                onMove: {
                    self.saves += 1
                    self.settings.setNotePosition($1, for: $0)
                }
            )
        }

        var stored: [DrumType: Position] { DrumNotationSettingsManager.loadPositions(from: userDefaults) }

        func drag(_ drum: DrumType, by distance: CGFloat, in geometry: DrumStaffGeometry) {
            editor.dragChanged(
                from: geometry.noteCenter(of: drum, at: settings.getNotePosition(for: drum)), by: distance, geometry
            )
        }
    }

    private let defaults = Dictionary(uniqueKeysWithValues: DrumType.allCases.map { ($0, $0.notePosition) })

    @Test("Dragging the snare to the third space saves exactly that")
    func dragSaves() {
        for geometry in [wide, narrow] {
            let bench = Bench()
            bench.drag(.snare, by: -2, in: geometry)
            #expect(bench.move == DrumStaffMove(drum: .snare, start: .line3, position: .line3))
            bench.drag(.snare, by: -geometry.lineSpacing * 0.4, in: geometry)
            #expect(bench.move == DrumStaffMove(drum: .snare, start: .line3, position: .spaceBetween3And4))
            #expect(bench.stored == defaults, "nothing is saved before the drum is let go")

            bench.editor.dragEnded()
            #expect(bench.move == nil)
            var expected = defaults
            expected[.snare] = .spaceBetween3And4
            #expect(bench.stored == expected)
            #expect(bench.saves == 1)
        }
    }

    @Test("Dragging far beyond either end stops at the third ledger line")
    func dragStops() {
        let bench = Bench()
        bench.drag(.kick, by: -5_000, in: narrow)
        #expect(bench.move?.position == .aboveLine7)
        bench.drag(.kick, by: 5_000, in: narrow)
        #expect(bench.move?.position == .belowLine3)
    }

    @Test("An interrupted drag saves nothing and puts the drum back")
    func interruptedDrag() {
        let bench = Bench()
        bench.drag(.snare, by: -60, in: wide)
        #expect(bench.move != nil)
        bench.editor.dragInterrupted()
        #expect(bench.move == nil && bench.saves == 0 && bench.stored == defaults)
        // What may still come from the gesture changes nothing.
        bench.editor.dragEnded()
        #expect(bench.saves == 0)
    }

    @Test("A drum that another window moves while it is held here keeps that change unless it is moved here too")
    func movedInAnotherWindowWhileHeld() {
        for isDragged in [false, true] {
            let bench = Bench()
            let start = wide.noteCenter(of: .snare, at: .line3)
            bench.editor.dragChanged(from: start, by: 0, wide)
            DrumNotationSettingsManager(userDefaults: bench.userDefaults).setNotePosition(.line1, for: .snare)
            bench.settings.loadSettings()
            if isDragged {
                bench.editor.dragChanged(from: start, by: -wide.lineSpacing / 2, wide)
                #expect(bench.move?.position == .spaceBetween3And4, "counted from where the drag began")
            }

            bench.editor.dragEnded()
            #expect(bench.move == nil)
            #expect(bench.saves == (isDragged ? 1 : 0))
            #expect(bench.stored[.snare] == (isDragged ? .spaceBetween3And4 : .line1))
        }
    }

    @Test("A drag beside the drums moves none")
    func dragBesideDrums() {
        let bench = Bench()
        bench.editor.dragChanged(from: CGPoint(x: 5, y: 5), by: -60, wide)
        bench.editor.dragEnded()
        #expect(bench.move == nil && bench.saves == 0)
    }

    @Test("A position saved further out is drawn at the edge and stays saved until the drum moves")
    func positionOutsideTheRange() {
        let bench = Bench()
        bench.settings.setNotePosition(.aboveLine9, for: .crash)
        #expect(DrumStaffGeometry.shown(.aboveLine9) == .aboveLine7)
        #expect(DrumStaffGeometry.shown(.belowLine6) == .belowLine3)
        #expect(wide.noteCenter(of: .crash, at: .aboveLine9) == wide.noteCenter(of: .crash, at: .aboveLine7))

        bench.drag(.crash, by: 0, in: wide)
        bench.editor.dragEnded()
        bench.editor.step(.crash, up: true)
        #expect(bench.saves == 0 && bench.stored[.crash] == .aboveLine9)

        bench.drag(.crash, by: wide.lineSpacing, in: wide)
        bench.editor.dragEnded()
        #expect(bench.stored[.crash] == .aboveLine6)
    }

    #if os(macOS)
    // MARK: - The mounted section

    private func mounted(_ userDefaults: UserDefaults) -> HostedAccessibilitySession {
        HostedAccessibilitySession(
            of: GeometryReader {
                DrumNotationSettingsView(layout: SettingsLayout(size: $0.size), userDefaults: userDefaults) {}
            },
            viewport: CGSize(width: 1280, height: 744)
        )
    }

    @Test("A mouse drag on a drum moves and saves it, and one beside the drums changes nothing")
    func mouseDrag() throws {
        let bench = Bench()
        let session = mounted(bench.userDefaults)
        defer { session.close() }
        func center(of drum: DrumType) throws -> CGPoint {
            let frame = try #require(
                session.frames().first { $0.identifier == "drumStaff-\(drum.storageKey)" }?.frame
            )
            return CGPoint(x: frame.midX, y: frame.midY)
        }

        // One position is half a line distance, about 14pt here. Up is a larger y on the screen.
        let snare = try center(of: .snare)
        session.drag(from: snare, by: CGSize(width: 3, height: 14)) {
            #expect(session.node(labeled: "Snare")?.value == "Third space")
            #expect(bench.stored == defaults, "nothing is saved before the drum is let go")
        }
        #expect(session.node(labeled: "Snare")?.value == "Third space")
        var expected = defaults
        expected[.snare] = .spaceBetween3And4
        #expect(bench.stored == expected)

        // Far above the kick is nothing to take hold of.
        let kick = try center(of: .kick)
        session.drag(from: CGPoint(x: kick.x, y: kick.y + 150), by: CGSize(width: 0, height: -60))
        #expect(bench.stored == expected)
    }

    @Test("VoiceOver reads each drum with its position, and moves it one position at a time")
    func voiceOver() throws {
        let bench = Bench()
        bench.settings.setNotePosition(.aboveLine6, for: .ride)
        let session = mounted(bench.userDefaults)
        defer { session.close() }

        for drum in DrumType.allCases {
            let node = try #require(session.node(labeled: drum.displayName), "\(drum)")
            #expect(node.value == bench.settings.getNotePosition(for: drum).displayName)
        }
        #expect(session.labels().labels.filter { $0 == "Snare" }.count == 1)

        #expect(session.adjust(targetLabel: "Snare", up: true).found)
        #expect(session.node(labeled: "Snare")?.value == "Third space")
        #expect(bench.stored[.snare] == .spaceBetween3And4)
        _ = session.adjust(targetLabel: "Snare", up: false)
        _ = session.adjust(targetLabel: "Snare", up: false)
        #expect(session.node(labeled: "Snare")?.value == "Second space")
        #expect(bench.stored[.snare] == .spaceBetween2And3)

        for _ in 0..<3 { _ = session.adjust(targetLabel: "Ride", up: true) }
        #expect(session.node(labeled: "Ride")?.value == "Third line above")
        #expect(bench.stored[.ride] == .aboveLine7)
    }

    @Test("Reset asks first: Cancel and Escape keep the positions, Reset restores the defaults")
    func reset() async throws {
        let bench = Bench()
        for drum in DrumType.allCases { bench.settings.setNotePosition(.line2, for: drum) }
        let moved = bench.stored
        let session = mounted(bench.userDefaults)
        defer { session.close() }

        #expect(session.press(targetLabel: "Reset all…").accepted)
        #expect(session.presentedSheetWindow() != nil)
        #expect(session.presentedSheetShows(label: "Reset drum notation?"))
        #expect(bench.stored == moved)
        #expect(session.pressInPresentedSheet(targetLabel: "Cancel").accepted)
        #expect(await session.waitUntilSheetsDismissed())
        #expect(bench.stored == moved)

        #expect(session.press(targetLabel: "Reset all…").accepted)
        let sheet = try #require(session.presentedSheetWindow())
        sheet.cancelOperation(nil)
        #expect(await session.waitUntilSheetsDismissed())
        #expect(bench.stored == moved)

        #expect(session.press(targetLabel: "Reset all…").accepted)
        #expect(session.pressInPresentedSheet(targetLabel: "Reset").accepted)
        #expect(await session.waitUntilSheetsDismissed())
        #expect(bench.stored == defaults)
        #expect(session.node(labeled: "Snare")?.value == "Third line")
    }
    #endif
}
