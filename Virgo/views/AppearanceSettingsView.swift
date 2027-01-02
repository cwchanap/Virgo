//
//  AppearanceSettingsView.swift
//  Virgo
//
//  Settings > Appearance: Light, Dark or System. Persisted via @AppStorage and
//  applied at the app root through `.preferredColorScheme`.
//

import SwiftUI

struct AppearanceSettingsView: View {
    @AppStorage(AppearanceMode.storageKey) private var appearanceMode: AppearanceMode = .system
    @Environment(\.colorScheme) private var colorScheme

    let layout: SettingsLayout
    let onBack: () -> Void

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }
    private var isStacked: Bool { layout.contentWidth < 390 }

    var body: some View {
        SettingsPanel(title: "Appearance", layout: layout, onBack: onBack) {
            let arrangement = isStacked
                ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
            arrangement {
                ForEach([AppearanceMode.light, .dark, .system]) { mode in
                    AppearanceCard(
                        mode: mode, isSelected: mode == appearanceMode, isStacked: isStacked,
                        action: { appearanceMode = mode }
                    )
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Text("Gameplay and results follow this too.")
                .font(ToyboxType.body)
                .foregroundStyle(theme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
            // Only where there is room for it.
            GeometryReader { room in
                if room.size.height >= 180 { ToyboxConfetti().frame(maxHeight: 260) }
            }
        }
    }
}

/// One choice: a small drawing of the app in that look, and its name.
private struct AppearanceCard: View {
    @Environment(\.colorScheme) private var colorScheme

    let mode: AppearanceMode
    let isSelected: Bool
    let isStacked: Bool
    let action: () -> Void

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        Button(action: action) {
            let arrangement = isStacked
                ? AnyLayout(HStackLayout(spacing: 14)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            arrangement {
                art
                HStack(spacing: 10) {
                    radio(theme)
                    Text(mode.label)
                        .font(ToyboxType.rubik(19, weight: .extraBold))
                        .foregroundStyle(isSelected ? theme.selectedText : theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16 + ToyboxMetrics.outlineWidth)
        }
        .buttonStyle(ToyboxSelectableRowButtonStyle(isSelected: isSelected))
        .accessibilityLabel(mode.label)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("appearance-\(mode.rawValue)")
    }

    private var art: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .circular)
        return AppearanceArt(mode: mode)
            .frame(width: isStacked ? 132 : nil, height: isStacked ? 84 : nil)
            .aspectRatio(217 / 149, contentMode: .fit)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    (mode == .light ? ToyboxTheme.light : .dark).outline, lineWidth: ToyboxMetrics.outlineWidth
                )
            }
    }

    private func radio(_ theme: ToyboxTheme) -> some View {
        ZStack {
            if isSelected {
                Circle().fill(theme.selectedText)
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(theme.selectedFill)
            } else {
                Circle().strokeBorder(theme.outline, lineWidth: ToyboxMetrics.outlineWidth)
            }
        }
        .frame(width: 28, height: 28)
    }
}

/// The Songs screen in a few shapes, drawn 156 by 100 and scaled to fill.
private struct AppearanceArt: View {
    let mode: AppearanceMode

    var body: some View {
        Canvas { context, size in
            let scale = max(size.width / 156, size.height / 100)
            context.translateBy(x: (size.width - 156 * scale) / 2, y: (size.height - 100 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            draw(mode == .dark ? .dark : .light, in: context)
            if mode == .system {
                context.clip(to: Path {
                    $0.addLines([(92, 0), (156, 0), (156, 100), (64, 100)].map { CGPoint(x: $0.0, y: $0.1) })
                    $0.closeSubpath()
                })
                draw(.dark, in: context)
            }
        }
    }

    private func draw(_ theme: ToyboxTheme, in context: GraphicsContext) {
        func box(_ rect: CGRect, radius: CGFloat, fill: Color, in context: GraphicsContext) {
            let path = Path(roundedRect: rect, cornerRadius: radius)
            context.fill(path, with: .color(fill))
            context.stroke(path, with: .color(theme.outline), lineWidth: 2)
        }
        context.fill(Path(CGRect(x: 0, y: 0, width: 156, height: 100)), with: .color(theme.ground))
        var tilted = context
        tilted.translateBy(x: 26, y: 15)
        tilted.rotate(by: .degrees(-3))
        box(CGRect(x: -14, y: -6, width: 28, height: 12), radius: 4, fill: ToyboxCandy.sun.color, in: tilted)
        context.fill(
            Path(roundedRect: CGRect(x: 47, y: 12, width: 46, height: 7), cornerRadius: 3.5), with: .color(theme.ink)
        )
        let candies: [ToyboxCandy] = [.tomato, .mint, .sun, .sky, .pink, .grape]
        for (index, candy) in candies.enumerated() {
            let x = CGFloat(12 + 46 * (index % 3)), y = CGFloat(28 + 25 * (index / 3))
            box(CGRect(x: x, y: y, width: 40, height: 20), radius: 6, fill: theme.card, in: context)
            let dot = Path(ellipseIn: CGRect(x: x + 4, y: y + 5, width: 10, height: 10))
            context.fill(dot, with: .color(candy.color))
            context.stroke(dot, with: .color(theme.outline), lineWidth: 1.5)
        }
        box(CGRect(x: 48, y: 82, width: 60, height: 10), radius: 5, fill: theme.card, in: context)
    }
}
