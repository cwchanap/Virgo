//
//  ToyboxFlowLayout.swift
//  Virgo
//
//  Minimal flow layout: children keep their ideal sizes and wrap onto
//  further lines when the proposed width runs out (VIRGO-39 header chips —
//  the app had no flow layout). Lines are leading-aligned; children are
//  vertically centred within their line.
//

import SwiftUI

struct ToyboxFlowLayout: Layout {
    var spacing: CGFloat = 8

    private struct Line {
        var frames: [CGRect] = []
        var height: CGFloat = 0
    }

    /// One pass computing each child's fitting size and its line-local frame.
    /// With a finite proposal every child is measured against that width, so
    /// an oversized child fits (its text wraps) instead of overflowing; with
    /// no proposal children keep their ideal size.
    private func arrange(proposalWidth: CGFloat?, subviews: Subviews) -> [Line] {
        let maxWidth = proposalWidth ?? .infinity
        let childProposal: ProposedViewSize
        if let proposalWidth, proposalWidth.isFinite {
            childProposal = ProposedViewSize(width: proposalWidth, height: nil)
        } else {
            childProposal = .unspecified
        }
        var lines = [Line()]
        var x: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(childProposal)
            if !lines[lines.count - 1].frames.isEmpty, x + size.width > maxWidth {
                lines.append(Line())
                x = 0
            }
            lines[lines.count - 1].frames.append(
                CGRect(x: x, y: 0, width: size.width, height: size.height)
            )
            x += size.width + spacing
        }
        for index in lines.indices {
            lines[index].height = lines[index].frames.map(\.height).max() ?? 0
        }
        return lines
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = arrange(proposalWidth: proposal.width, subviews: subviews)
        let height = lines.reduce(0) { $0 + $1.height } + CGFloat(max(0, lines.count - 1)) * spacing
        let width = lines.reduce(CGFloat(0)) { max($0, $1.frames.map(\.maxX).max() ?? 0) }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let lines = arrange(proposalWidth: proposal.width, subviews: subviews)
        var subviewIndex = 0
        var y = bounds.minY
        for line in lines {
            for frame in line.frames {
                subviews[subviewIndex].place(
                    at: CGPoint(x: bounds.minX + frame.minX, y: y + (line.height - frame.height) / 2),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(frame.size)
                )
                subviewIndex += 1
            }
            y += line.height + spacing
        }
    }
}
