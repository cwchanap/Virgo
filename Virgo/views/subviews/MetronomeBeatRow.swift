//
//  MetronomeBeatRow.swift
//  Virgo
//
//  One pad per beat. The larger pad is the downbeat, and the lit one plays now.
//

import SwiftUI

struct MetronomeBeatRow: View {
    @Environment(\.colorScheme) private var colorScheme

    let beats: Int
    /// 1-based, or none while stopped.
    let litBeat: Int?
    let sizes: MetronomePadSizes

    static let candies: [ToyboxCandy] = [.tomato, .sun, .mint, .sky]

    static func label(beat: Int, isLit: Bool) -> String {
        [String(beat), beat == 1 ? "downbeat" : nil, isLit ? "playing" : nil]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    var body: some View {
        HStack(spacing: sizes.spacing) {
            ForEach(1...max(1, beats), id: \.self) { beat in
                pad(beat, isLit: beat == litBeat)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Beats")
    }

    private func pad(_ beat: Int, isLit: Bool) -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let candy = Self.candies[(beat - 1) % Self.candies.count]
        let size = beat == 1 ? sizes.downbeat : sizes.other
        return Text(String(beat))
            // Keeps its size: the pads are already large.
            .font(RubikFont.font(weight: ToyboxFontWeight.black.rawValue, size: size * 0.35))
            .foregroundStyle(isLit ? theme.textOnCandy : theme.ink)
            .frame(width: size, height: size)
            .background {
                if isLit {
                    Circle()
                        .inset(by: ToyboxMetrics.outlineWidth)
                        .strokeBorder(theme.card, lineWidth: sizes.other < 70 ? 3 : 5)
                }
            }
            .toyboxSlab(
                fill: isLit ? candy.color : theme.paleTint(candy, .pad),
                cornerRadius: size / 2,
                shadowOffset: ToyboxMetrics.smallShadow,
                isPressed: isLit
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.label(beat: beat, isLit: isLit))
    }
}

/// The −10, −1, +1 and +10 buttons.
struct MetronomeStepButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme

    let size: CGSize
    let fontSize: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        return configuration.label
            .font(ToyboxType.rubik(fontSize, weight: .black))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 6)
            .frame(width: size.width, height: size.height)
            .toyboxSlab(
                cornerRadius: ToyboxMetrics.smallCardRadius,
                shadowOffset: ToyboxMetrics.smallShadow,
                isPressed: configuration.isPressed
            )
    }
}

#if DEBUG
private struct MetronomePiecesPreview: View {
    var body: some View {
        VStack(spacing: 24) {
            MetronomeBeatRow(beats: 4, litBeat: nil, sizes: MetronomeLayout.previewPads)
            MetronomeBeatRow(beats: 5, litBeat: 1, sizes: MetronomeLayout.previewPads)
            Button("+10") {}
                .buttonStyle(MetronomeStepButtonStyle(size: CGSize(width: 84, height: 68), fontSize: 24))
        }
        .padding(40)
        .toyboxSurface()
    }
}

private extension MetronomeLayout {
    static let previewPads = MetronomeLayout(size: CGSize(width: 1280, height: 744)).beatPads(beats: 5)
}

#Preview("Light") {
    MetronomePiecesPreview().preferredColorScheme(.light)
}

#Preview("Dark") {
    MetronomePiecesPreview().preferredColorScheme(.dark)
}
#endif
