//
//  DrumStaffEditor.swift
//  Virgo
//
//  The staves with one note head per drum, which the player drags up or down.
//  It gets the positions and reports a move; storing them is up to its parent.
//

import DrumNotation
import SwiftUI

/// A drum that is being dragged, and the position it would get now.
struct DrumStaffMove: Equatable {
    let drum: DrumType
    /// The stored position when the drag began. Another window may store a new one meanwhile.
    let start: GameplayLayout.NotePosition
    var position: GameplayLayout.NotePosition
}

struct DrumStaffEditor: View {
    typealias Position = GameplayLayout.NotePosition

    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    /// Falls back to false by itself when the system interrupts the drag.
    @GestureState private var isTouching = false

    /// Of the whole editor, for its least and greatest height.
    let width: CGFloat
    /// The stored position of each drum.
    let position: (DrumType) -> Position
    @Binding var move: DrumStaffMove?
    let onMove: (DrumType, Position) -> Void

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        let heights = Self.heights(width: width, textScale: textScale)
        GeometryReader { area in
            staves(DrumStaffGeometry(width: area.size.width, height: area.size.height, textScale: textScale))
        }
        .frame(minHeight: heights.lowerBound, maxHeight: heights.upperBound)
        .padding(ToyboxMetrics.outlineWidth)
        .toyboxSlab(cornerRadius: ToyboxMetrics.smallCardRadius, shadowOffset: ToyboxMetrics.noShadow)
    }

    /// The least and greatest height of the staves for the whole editor's width, outline included.
    static func heights(width: CGFloat, textScale: CGFloat) -> ClosedRange<CGFloat> {
        DrumStaffGeometry.heights(width: width - 2 * ToyboxMetrics.outlineWidth, textScale: textScale)
    }

    // MARK: - Drawing

    private func staves(_ geometry: DrumStaffGeometry) -> some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in drawLines(geometry, in: context) }
                .accessibilityHidden(true)
            ForEach(geometry.staves.flatMap { $0 }, id: \.self) { drum in
                caption(of: drum, geometry)
                head(of: drum, geometry)
            }
        }
        .contentShape(touchAreas(geometry))
        .gesture(drag(geometry))
        .onChange(of: isTouching) { _, isTouching in
            if !isTouching { dragInterrupted() }
        }
    }

    private func drawLines(_ geometry: DrumStaffGeometry, in context: GraphicsContext) {
        let lineColor = GraphicsContext.Shading.color(GameplayNotationColors.resolve(colorScheme).staffLines)
        let ends = (left: CGFloat(12), right: geometry.width - 12)
        for stave in geometry.staves.indices {
            let lines = geometry.lines(ofStave: stave)
            for line in lines {
                context.stroke(Self.line(ends.left, line, ends.right, line), with: lineColor, lineWidth: 2.5)
            }
            for end in [ends.left, ends.right] {
                context.stroke(Self.line(end, lines[0], end, lines[4]), with: lineColor, lineWidth: 3)
            }
            for clefBar in [CGFloat(28), 40] {
                let bar = Self.line(clefBar, lines[1], clefBar, lines[3])
                context.stroke(bar, with: .color(theme.ink), lineWidth: 7)
            }
        }
        for drum in DrumType.allCases {
            let x = geometry.noteCenter(of: drum, at: shownPosition(of: drum)).x
            for line in geometry.ledgerLines(of: drum, at: shownPosition(of: drum)) {
                let half = min(23, geometry.columnWidth / 2)
                context.stroke(
                    Self.line(x - half, line, x + half, line),
                    with: .color(theme.ink), style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                )
            }
        }
    }

    private static func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) -> Path {
        Path {
            $0.move(to: CGPoint(x: x1, y: y1))
            $0.addLine(to: CGPoint(x: x2, y: y2))
        }
    }

    private func head(of drum: DrumType, _ geometry: DrumStaffGeometry) -> some View {
        let shown = shownPosition(of: drum)
        let center = geometry.noteCenter(of: drum, at: shown)
        return DrumStaffHead(drum: drum, isMoving: move?.drum == drum)
            .frame(width: geometry.columnWidth, height: ToyboxMetrics.minTouchTarget)
            .contentShape(.accessibility, Rectangle())
            .accessibilityElement()
            .accessibilityLabel(drum.displayName)
            .accessibilityValue(shown.displayName)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(drum, up: true)
                case .decrement: step(drum, up: false)
                @unknown default: break
                }
            }
            .accessibilityIdentifier("drumStaff-\(drum.storageKey)")
            .position(center)
            .zIndex(move?.drum == drum ? 1 : 0)
    }

    private func caption(of drum: DrumType, _ geometry: DrumStaffGeometry) -> some View {
        let isMoving = move?.drum == drum
        return VStack(spacing: 2) {
            ToyboxDrumPicture(drum: drum, size: geometry.pictureSize)
            Text(drum.displayName)
                .font(ToyboxType.rubik(geometry.nameSize, weight: isMoving ? .extraBold : .bold))
                .foregroundStyle(isMoving ? theme.ink : theme.mutedText)
                .multilineTextAlignment(.center)
                // A single word shrinks instead of breaking.
                .lineLimit(drum.displayName.contains(" ") ? 2 : 1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 2)
        }
        .frame(
            width: geometry.columnWidth, height: geometry.pictureSize + geometry.nameHeight, alignment: .top
        )
        .accessibilityHidden(true)
        .offset(
            x: geometry.noteCenter(of: drum, at: .line3).x - geometry.columnWidth / 2,
            y: geometry.pictureTop(of: drum)
        )
    }

    // MARK: - Moving

    private func shownPosition(of drum: DrumType) -> Position {
        move.flatMap { $0.drum == drum ? $0.position : nil } ?? DrumStaffGeometry.shown(position(drum))
    }

    /// Only the drums react, so a drag beside them scrolls.
    private func touchAreas(_ geometry: DrumStaffGeometry) -> Path {
        Path { path in
            for drum in DrumType.allCases {
                path.addRect(geometry.touchArea(of: drum, at: position(drum)))
            }
        }
    }

    private func drag(_ geometry: DrumStaffGeometry) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isTouching) { _, isTouching, _ in isTouching = true }
            .onChanged { dragChanged(from: $0.startLocation, by: $0.translation.height, geometry) }
            .onEnded { _ in dragEnded() }
    }

    func dragChanged(from start: CGPoint, by distance: CGFloat, _ geometry: DrumStaffGeometry) {
        let drum = move?.drum ?? DrumType.allCases.first {
            geometry.touchArea(of: $0, at: position($0)).contains(start)
        }
        guard let drum else { return }
        let begun = move?.start ?? position(drum)
        let moved = DrumStaffMove(
            drum: drum, start: begun, position: geometry.position(from: begun, draggedBy: distance)
        )
        if move != moved { move = moved }
    }

    func dragEnded() {
        guard let move else { return }
        self.move = nil
        // A tap on a drum that is stored further out leaves it there.
        if move.position != DrumStaffGeometry.shown(move.start) { onMove(move.drum, move.position) }
    }

    func dragInterrupted() {
        if move != nil { move = nil }
    }

    func step(_ drum: DrumType, up: Bool) {
        guard let next = DrumStaffGeometry.position(after: position(drum), up: up) else { return }
        onMove(drum, next)
    }
}

/// A note head in the drum's colour, with the shape gameplay gives it.
private struct DrumStaffHead: View {
    @Environment(\.colorScheme) private var colorScheme

    let drum: DrumType
    let isMoving: Bool

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let ink = theme.textOnCandy
        let diameter: CGFloat = isMoving ? 42 : 34
        ZStack {
            if isMoving {
                Circle().fill(theme.shadow).frame(width: diameter + 3, height: diameter + 3).offset(x: 4, y: 4)
            }
            Circle().fill(drum.toyboxCandy.color).stroke(ink, lineWidth: 3).frame(width: diameter, height: diameter)
            switch drum.noteheadStyle {
            case .normal:
                Ellipse().fill(ink).frame(width: 18, height: 12.8).rotationEffect(.degrees(-20))
            case .x:
                Path {
                    $0.move(to: .zero)
                    $0.addLine(to: CGPoint(x: 14, y: 14))
                    $0.move(to: CGPoint(x: 0, y: 14))
                    $0.addLine(to: CGPoint(x: 14, y: 0))
                }
                .stroke(ink, lineWidth: 3)
                .frame(width: 14, height: 14)
            case .diamond:
                Rectangle().fill(ink).frame(width: 12, height: 12).rotationEffect(.degrees(45))
            }
        }
    }
}

extension DrumType {
    /// As gameplay draws it.
    var noteheadStyle: PercussionNoteheadStyle {
        DrumNotationCatalog.defaultDefinition(for: self)
            .map { VirgoNotationAdapter.noteheadStyle(for: $0.noteType) } ?? .normal
    }
}
