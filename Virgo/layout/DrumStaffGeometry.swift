//
//  DrumStaffGeometry.swift
//  Virgo
//
//  Where the drum notation editor draws its staves and drums, and which
//  position a point belongs to. Positions come from gameplay's own values.
//

import CoreGraphics

struct DrumStaffGeometry: Equatable {
    typealias Position = GameplayLayout.NotePosition

    /// The positions a drum can be moved to, from the top: up to three ledger lines on either side.
    static let positions = Position.allCases.filter { (-7...3).contains(lines(below: $0)) }

    /// Where a stored position is drawn: one further out is drawn at the edge.
    static func shown(_ position: Position) -> Position {
        nearest(to: lines(below: position))
    }

    /// The staves, each with its drums from left to right.
    let staves: [[DrumType]]
    let width: CGFloat
    let lineSpacing: CGFloat
    let pictureSize: CGFloat
    let nameHeight: CGFloat
    private let isCompact: Bool

    private static let drums: [DrumType] = [
        .crash, .hiHat, .ride, .tom1, .tom2, .snare, .tom3, .kick, .hiHatPedal, .cowbell
    ]
    private static let lineSpacings: ClosedRange<CGFloat> = 14...30
    /// Above the highest and below the lowest position.
    private static let margin: CGFloat = 22
    private static let trailing: CGFloat = 12

    /// `textScale` is how much the system setting enlarges the names.
    init(width: CGFloat, height: CGFloat, textScale: CGFloat = 1) {
        // 560pt with the outline around the staff.
        let staves = width < 554 ? [Array(Self.drums[..<5]), Array(Self.drums[5...])] : [Self.drums]
        let staveHeight = height / CGFloat(staves.count)
        let columnWidth = (width - 74 - Self.trailing) / CGFloat(staves[0].count)
        // Two lines of names.
        let nameGrowth = 28 * (max(1, textScale) - 1)

        func spacing(picture: CGFloat, name: CGFloat) -> CGFloat {
            (staveHeight - 2 * Self.margin - picture - name) / 10
        }
        isCompact = columnWidth < 64 || spacing(picture: 40, name: 42 + nameGrowth) < Self.lineSpacings.lowerBound
        pictureSize = isCompact ? 32 : 40
        nameHeight = (isCompact ? 38 : 42) + nameGrowth
        let fitting = spacing(picture: pictureSize, name: nameHeight)
        lineSpacing = min(max(fitting, Self.lineSpacings.lowerBound), Self.lineSpacings.upperBound)
        self.staves = staves
        self.width = width
    }

    /// The heights between which the distance of the lines follows the height.
    static func heights(width: CGFloat, textScale: CGFloat) -> ClosedRange<CGFloat> {
        let lowest = DrumStaffGeometry(width: width, height: 0, textScale: textScale).height
        let highest = DrumStaffGeometry(width: width, height: .greatestFiniteMagnitude, textScale: textScale).height
        return lowest...highest
    }

    var nameSize: CGFloat { isCompact ? 12 : 13 }

    // MARK: - Size

    var staveHeight: CGFloat { 2 * Self.margin + 10 * lineSpacing + pictureSize + nameHeight }
    var height: CGFloat { staveHeight * CGFloat(staves.count) }

    /// Right of the clef. Every drum keeps a width of 44pt, if need be over the clef's margin.
    private var columnsStart: CGFloat {
        let count = CGFloat(staves[0].count)
        let preferred: CGFloat = staves.count == 1 ? 74 : 52
        return min(preferred, width - Self.trailing - ToyboxMetrics.minTouchTarget * count)
    }

    var columnWidth: CGFloat { (width - Self.trailing - columnsStart) / CGFloat(staves[0].count) }

    // MARK: - Places

    /// The five lines of a staff, from the bottom one.
    func lines(ofStave stave: Int) -> [CGFloat] {
        (0..<5).map { y(linesBelow: -CGFloat($0), stave: stave) }
    }

    func noteCenter(of drum: DrumType, at position: Position) -> CGPoint {
        let (stave, column) = place(of: drum)
        return CGPoint(
            x: columnsStart + (CGFloat(column) + 0.5) * columnWidth,
            y: y(linesBelow: Self.lines(below: Self.shown(position)), stave: stave)
        )
    }

    /// The short lines between the staff and a drum outside it.
    func ledgerLines(of drum: DrumType, at position: Position) -> [CGFloat] {
        let below = Self.lines(below: Self.shown(position))
        let ledgers = below > 0 ? Array(stride(from: 1, through: below, by: 1))
            : Array(stride(from: -5, through: below, by: -1))
        return ledgers.map { y(linesBelow: $0, stave: place(of: drum).stave) }
    }

    /// Where a drum's picture starts. Its name follows below.
    func pictureTop(of drum: DrumType) -> CGFloat {
        y(linesBelow: 3, stave: place(of: drum).stave) + Self.margin
    }

    /// What a finger or the pointer can take hold of.
    func touchArea(of drum: DrumType, at position: Position) -> CGRect {
        let center = noteCenter(of: drum, at: position)
        let height = ToyboxMetrics.minTouchTarget
        return CGRect(x: center.x - columnWidth / 2, y: center.y - height / 2, width: columnWidth, height: height)
    }

    // MARK: - Moving

    /// Where a drum goes that was at `position` and was dragged down by `distance`.
    func position(from position: Position, draggedBy distance: CGFloat) -> Position {
        Self.nearest(to: Self.lines(below: Self.shown(position)) + distance / lineSpacing)
    }

    /// The next position up or down, or nil at the end.
    static func position(after position: Position, up: Bool) -> Position? {
        guard let index = positions.firstIndex(of: shown(position)) else { return nil }
        let next = index + (up ? -1 : 1)
        return positions.indices.contains(next) ? positions[next] : nil
    }

    // MARK: - Helpers

    /// How many line distances a position is below the bottom line, as gameplay has it.
    private static func lines(below position: Position) -> CGFloat {
        position.yOffset / GameplayLayout.staffLineSpacing
    }

    private static func nearest(to linesBelow: CGFloat) -> Position {
        positions.min { abs(lines(below: $0) - linesBelow) < abs(lines(below: $1) - linesBelow) } ?? .line3
    }

    private func place(of drum: DrumType) -> (stave: Int, column: Int) {
        for (stave, drums) in staves.enumerated() {
            if let column = drums.firstIndex(of: drum) { return (stave, column) }
        }
        return (0, 0)
    }

    private func y(linesBelow: CGFloat, stave: Int) -> CGFloat {
        CGFloat(stave) * staveHeight + Self.margin + (7 + linesBelow) * lineSpacing
    }
}
