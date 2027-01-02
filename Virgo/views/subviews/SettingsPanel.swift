//
//  SettingsPanel.swift
//  Virgo
//
//  The detail of a Settings section: its title row, and the content that scrolls below it.
//

import SwiftUI

struct SettingsPanel<Accessory: View, Banner: View, Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    var subtitle: String?
    let layout: SettingsLayout
    let onBack: () -> Void
    /// Takes the title row's place while it is there.
    let banner: Banner?
    @ViewBuilder let accessory: () -> Accessory
    @ViewBuilder let content: () -> Content

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        // One structure for both widths, so a resize across 800pt keeps the content's state.
        let outline = layout.isSplit ? ToyboxMetrics.outlineWidth : 0
        let radius = layout.isSplit ? ToyboxMetrics.cardRadius : 0
        panel
            .clipShape(RoundedRectangle(cornerRadius: max(0, radius - outline), style: .circular))
            .padding(outline)
            .toyboxSlab(
                fill: layout.isSplit ? theme.card : .clear,
                outlineWidth: outline,
                cornerRadius: radius,
                shadowOffset: layout.isSplit ? ToyboxMetrics.cardShadow : ToyboxMetrics.noShadow
            )
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: layout.detailSpacing) {
            titleRow
                .opacity(banner == nil ? 1 : 0)
                .overlay { banner }
                .padding(.horizontal, inset)
                .padding(.top, layout.isSplit ? layout.cardPadding : layout.top)
            GeometryReader { area in
                ScrollView {
                    VStack(alignment: .leading, spacing: layout.detailSpacing) {
                        if let scrollingSubtitle {
                            subtitleText(scrollingSubtitle)
                        }
                        content()
                    }
                    .padding(.horizontal, inset)
                    .padding(.bottom, layout.isSplit ? layout.cardPadding : layout.bottom)
                    .frame(maxWidth: .infinity, minHeight: area.size.height, alignment: .topLeading)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            // Closer to the title. Inside the scroll view this would cut off the text.
            .padding(.top, scrollingSubtitle == nil ? 0 : -4)
        }
    }

    private var scrollingSubtitle: String? { layout.hasSubtitleInTitleRow ? nil : subtitle }

    /// The scroll view reaches the edges, so it does not cut off shadows.
    private var inset: CGFloat { layout.isSplit ? layout.cardPadding : layout.side }

    private var titleRow: some View {
        HStack(spacing: 12) {
            if !layout.isSplit {
                ToyboxRoundIconButton(
                    systemImage: "chevron.left", accessibilityLabel: "Back to Settings", action: onBack
                )
                .accessibilityIdentifier("settingsBackButton")
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(ToyboxType.rubik(28, weight: .black))
                    .tracking(-0.56)
                    .foregroundStyle(theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .accessibilityAddTraits(.isHeader)
                if layout.hasSubtitleInTitleRow, let subtitle {
                    subtitleText(subtitle)
                }
            }
            Spacer(minLength: 0)
            accessory()
        }
        .frame(minHeight: ToyboxMetrics.pillHeight)
    }

    private func subtitleText(_ text: String) -> some View {
        Text(text)
            .font(ToyboxType.body)
            .foregroundStyle(theme.mutedText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension SettingsPanel where Accessory == EmptyView, Banner == EmptyView {
    init(
        title: String,
        layout: SettingsLayout,
        onBack: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(
            title: title, layout: layout, onBack: onBack, banner: nil, accessory: { EmptyView() }, content: content
        )
    }
}

/// "Reset all…" in the title row, for the sections that can be reset.
struct SettingsResetButton: View {
    let layout: SettingsLayout
    let action: () -> Void

    var body: some View {
        if layout.hasSubtitleInTitleRow {
            ToyboxOutlineButton("Reset all…", systemImage: "arrow.clockwise", action: action)
        } else {
            ToyboxRoundIconButton(
                systemImage: "arrow.clockwise", accessibilityLabel: "Reset all…", action: action
            )
        }
    }
}
