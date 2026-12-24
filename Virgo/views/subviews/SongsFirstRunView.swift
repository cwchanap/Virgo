//
//  SongsFirstRunView.swift
//  Virgo
//

import SwiftUI

/// The Downloaded list on first run: nothing has been downloaded yet.
struct SongsFirstRunView: View {
    /// Confetti needs side margins that the narrow layout does not have.
    let showsConfetti: Bool
    let onBrowseServer: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    Image("kit-hero")
                        .resizable()
                        .scaledToFit()
                        .frame(width: kitWidth(in: proxy.size))
                        .padding(20)
                        // The white drum heads need a light tile in both modes.
                        .toyboxSlab(
                            fill: ToyboxTheme.light.card,
                            outlineColor: theme.outline,
                            outlineWidth: ToyboxMetrics.outlineWidth,
                            cornerRadius: ToyboxMetrics.cardRadius,
                            shadowOffset: ToyboxMetrics.cardShadow
                        )
                        .accessibilityHidden(true)
                    Text("No songs yet")
                        .font(ToyboxType.rubik(28, weight: .black))
                        .foregroundStyle(theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    ToyboxInkPillButton(
                        "Browse server",
                        systemImage: "arrow.down.to.line",
                        action: onBrowseServer
                    )
                }
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
        }
        .background {
            if showsConfetti {
                ToyboxConfetti()
            }
        }
    }

    /// 460pt, smaller when space is short, and clear of the confetti's side columns.
    private func kitWidth(in size: CGSize) -> CGFloat {
        let widest = showsConfetti ? size.width * 0.72 - 72 : size.width - 72
        // The kit is 3:2; 200pt is left for the title and the button.
        return max(160, min(460, widest, (size.height - 200) * 1.5))
    }
}
