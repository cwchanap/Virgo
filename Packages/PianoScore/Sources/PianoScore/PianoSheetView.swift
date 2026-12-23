import SheetMusicLayout
import SheetMusicUI
import SwiftUI

/// Draws a laid-out sheet in one ink colour, on nothing. It holds no state.
public struct PianoSheetView: View {
    private static let dimmedOpacity = 0.35

    private let sheet: PianoSheet
    private let ink: Color
    private let dimmedHand: PianoHand?

    public init(sheet: PianoSheet, ink: Color, dimmedHand: PianoHand? = nil) {
        self.sheet = sheet
        self.ink = ink
        self.dimmedHand = dimmedHand
    }

    public var body: some View {
        // One canvas per row, so only the rows in sight are drawn.
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(sheet.document.systems.indices, id: \.self) { index in
                let row = span(ofRow: index)
                Canvas { context, _ in draw(row: index, in: context) }
                    .frame(width: sheet.size.width, height: row.upperBound - row.lowerBound)
            }
        }
        .frame(width: sheet.size.width)
    }

    /// The rows split the whole height of the sheet between them, halfway through each gap.
    func span(ofRow index: Int) -> ClosedRange<CGFloat> {
        let systems = sheet.systems
        let top = index == 0 ? 0 : (systems[index - 1].frame.maxY + systems[index].frame.minY) / 2
        let bottom = index == systems.count - 1
            ? sheet.size.height : (systems[index].frame.maxY + systems[index + 1].frame.minY) / 2
        return top ... max(top, bottom)
    }

    func draw(row index: Int, in context: GraphicsContext) {
        let system = sheet.document.systems[index]
        let row = span(ofRow: index)
        var context = context
        context.translateBy(x: 0, y: -row.lowerBound)
        let staves = sheet.systems[index].staffFrames
        guard let dimmedHand, staves.count >= 2 else {
            return paint(system, into: context)
        }
        let split = (staves[0].maxY + staves[1].minY) / 2
        // The part name, left of the staves, is not dimmed.
        let left = staves[0].minX
        let top = dimmedHand == .right ? row.lowerBound : split
        let bottom = dimmedHand == .right ? split : row.upperBound
        let dimmed = Path(CGRect(x: left, y: top, width: sheet.size.width - left, height: bottom - top))

        var bright = context
        bright.clip(to: dimmed, options: .inverse)
        paint(system, into: bright)
        var faint = context
        faint.clip(to: dimmed)
        faint.opacity = Self.dimmedOpacity
        paint(system, into: faint)
    }

    private func paint(_ system: LayoutSystem, into context: GraphicsContext) {
        var context = context
        context.translateBy(x: 0, y: sheet.margin)
        context.drawLayer { layer in
            ScoreCanvasDrawing.drawSystem(system, metrics: sheet.document.metrics, into: &layer)
            // Everything drawn becomes ink, the file's own colours too.
            layer.blendMode = .sourceIn
            let all = CGRect(x: 0, y: -sheet.margin, width: sheet.size.width, height: sheet.size.height)
            layer.fill(Path(all), with: .color(ink))
        }
    }
}
