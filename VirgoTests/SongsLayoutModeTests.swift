import Testing
import Foundation
@testable import Virgo

@Suite("SongsLayoutMode")
struct SongsLayoutModeTests {
    @Test("width below threshold uses rows")
    func narrowUsesRows() {
        #expect(SongsLayoutMode.forWidth(699) == .rows)
    }

    @Test("width at threshold uses grid")
    func thresholdUsesGrid() {
        #expect(SongsLayoutMode.forWidth(SongsLayoutMode.gridMinWidth) == .grid)
        #expect(SongsLayoutMode.forWidth(700) == .grid)
    }

    @Test("wide width uses grid")
    func wideUsesGrid() {
        #expect(SongsLayoutMode.forWidth(1366) == .grid)
    }

    @Test("zero width falls back to rows")
    func zeroUsesRows() {
        #expect(SongsLayoutMode.forWidth(0) == .rows)
    }
}

@Suite("SongsHeaderLayout")
struct SongsHeaderLayoutTests {
    @Test(
        "one line from 1040, two lines down to 700, stacked below that",
        arguments: zip(
            [1366, 1040, 1039, 700, 699, 0] as [CGFloat],
            [SongsHeaderLayout.oneLine, .oneLine, .twoLines, .twoLines, .stacked, .stacked]
        )
    )
    func breakpoints(width: CGFloat, layout: SongsHeaderLayout) {
        #expect(SongsHeaderLayout.forWidth(width) == layout)
    }
}
