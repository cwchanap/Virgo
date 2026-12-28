//
//  MetronomeLayout.swift
//  Virgo
//
//  Sizes of the Metronome screen for the space above the dock.
//

import SwiftUI

struct MetronomeLayout: Equatable {
    enum Arrangement {
        case regular
        /// The regular width in a short window, such as the default Mac window.
        case short
        /// One column.
        case narrow
    }

    let arrangement: Arrangement
    private let width: CGFloat

    init(size: CGSize) {
        width = size.width
        if size.width < ToyboxMetrics.splitBreakpoint {
            arrangement = .narrow
        } else {
            arrangement = size.height < 680 ? .short : .regular
        }
    }

    // MARK: - Screen

    var hasCompactHeader: Bool { arrangement == .short || width < 700 }
    var hasConfetti: Bool { width >= 1100 }
    var headerSpacing: CGFloat { arrangement == .regular ? 22 : 12 }

    var margins: EdgeInsets {
        let side: CGFloat = width >= 1000 ? 44 : (width >= 700 ? 28 : 16)
        switch arrangement {
        case .regular: return EdgeInsets(top: 28, leading: side, bottom: 24, trailing: side)
        case .short: return EdgeInsets(top: 12, leading: side, bottom: 18, trailing: side)
        case .narrow: return EdgeInsets(top: 16, leading: side, bottom: 24, trailing: side)
        }
    }

    // MARK: - Card

    /// Beside confetti, the card leaves at least 8pt to the nearest shape.
    var cardWidth: CGFloat {
        let available = max(0, width - margins.leading - margins.trailing)
        if arrangement == .narrow { return available }
        return min(900, hasConfetti ? 0.76 * width - 68 : available)
    }

    /// The card grows to this height when there is room, and no further. Narrow cards fit their content.
    var cardMaxHeight: CGFloat? {
        switch arrangement {
        case .regular: return 640
        case .short: return 344
        case .narrow: return nil
        }
    }

    var cardPadding: EdgeInsets {
        switch arrangement {
        case .regular: return EdgeInsets(top: 22, leading: 30, bottom: 24, trailing: 30)
        case .short: return EdgeInsets(top: 15, leading: 30, bottom: 17, trailing: 30)
        case .narrow: return EdgeInsets(top: 19, leading: 19, bottom: 23, trailing: 19)
        }
    }

    // MARK: - Controls

    var numberSize: CGFloat {
        switch arrangement {
        case .regular: return 138
        case .short: return 84
        case .narrow: return 96
        }
    }

    var numberWidth: CGFloat? {
        switch arrangement {
        case .regular: return width < 1000 ? 272 : 300
        case .short: return 190
        case .narrow: return nil
        }
    }

    var stepButtonSize: CGSize {
        switch arrangement {
        case .regular: return CGSize(width: 84, height: 68)
        case .short: return CGSize(width: 84, height: 60)
        case .narrow: return CGSize(width: min(66, max(0, (contentWidth - 3 * 10) / 4)), height: 56)
        }
    }

    /// Without the "60" and "200" at its ends. Narrow sliders fill the card.
    var tempoSliderWidth: CGFloat? {
        if arrangement == .narrow { return nil }
        return arrangement == .regular && width < 1000 ? 480 : 520
    }

    var playButtonSize: CGFloat { arrangement == .short ? 72 : 84 }

    func beatPads(beats: Int) -> MetronomePadSizes {
        switch arrangement {
        case .regular: return MetronomePadSizes(downbeat: 116, other: 96, spacing: 26)
        case .short: return MetronomePadSizes(downbeat: 72, other: 60, spacing: 18)
        case .narrow:
            let spacing: CGFloat = 10
            let room = contentWidth - CGFloat(beats - 1) * spacing
            let other = min(72, max(0, room / (CGFloat(beats) + 0.2)))
            return MetronomePadSizes(downbeat: other * 1.2, other: other, spacing: spacing)
        }
    }

    private var contentWidth: CGFloat { max(0, cardWidth - cardPadding.leading - cardPadding.trailing) }
}

struct MetronomePadSizes: Equatable {
    let downbeat: CGFloat
    let other: CGFloat
    let spacing: CGFloat
}
