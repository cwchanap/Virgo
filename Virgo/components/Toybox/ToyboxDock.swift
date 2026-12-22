// Virgo/components/Toybox/ToyboxDock.swift
import SwiftUI

/// The floating dock card from the HPA-1014 shell boards: one row of four
/// destination buttons in a 36-radius slab (3pt inset outline, 5pt inner
/// breathing — 8 total from the edge — 6pt hard shadow, 4pt gaps). Follows
/// `ToyboxSegmentedControl`'s grouping: `.contain` shell, `.isSelected`
/// trait on the active button, full spoken label always exposed even when
/// the visible label is dropped in the narrow icon-only row. Selection is
/// shell-owned; this view only reports presses through `onSelect`.
struct ToyboxDock: View {
    let selection: AppDestination
    let onSelect: (AppDestination) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .body) private var scaledIconSize: CGFloat =
        ToyboxMetrics.dockIconSize

    // Keep the tile's default 9pt vertical margin so the selection pill
    // stays visible when Dynamic Type grows the tile past 52pt.
    private var dockTileVerticalMargin: CGFloat {
        (ToyboxMetrics.dockButtonHeight - ToyboxMetrics.dockIconTileSize) / 2
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            labeledRow(theme: ToyboxTheme.resolve(colorScheme))
            iconRow(theme: ToyboxTheme.resolve(colorScheme))
        }
        .padding(ToyboxMetrics.dockPadding)
        .toyboxSlab(
            fill: ToyboxTheme.resolve(colorScheme).card,
            outlineColor: ToyboxTheme.resolve(colorScheme).outline,
            outlineWidth: ToyboxMetrics.outlineWidth,
            cornerRadius: ToyboxMetrics.dockCornerRadius,
            shadowOffset: ToyboxMetrics.cardShadow
        )
        // Named card container (children stay queryable): geometry probes
        // measure clearance against the CARD top, not a button top.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dockCard")
    }

    private func labeledRow(theme: ToyboxTheme) -> some View {
        HStack(spacing: ToyboxMetrics.dockGap) {
            ForEach(AppDestination.allCases) { destination in
                dockButton(destination, theme: theme) {
                    HStack(spacing: ToyboxMetrics.dockIconLabelGap) {
                        symbol(destination, theme: theme)
                            .padding(.vertical, dockTileVerticalMargin)
                        Text(destination.title)
                            .font(ToyboxType.button)
                    }
                    .padding(.leading, ToyboxMetrics.dockLabelLeadingPadding)
                    .padding(.trailing, ToyboxMetrics.dockLabelTrailingPadding)
                    .frame(minHeight: ToyboxMetrics.dockButtonHeight)
                }
            }
        }
    }

    private func iconRow(theme: ToyboxTheme) -> some View {
        HStack(spacing: ToyboxMetrics.dockGap) {
            ForEach(AppDestination.allCases) { destination in
                dockButton(destination, theme: theme) {
                    symbol(destination, theme: theme)
                        .padding(.vertical, dockTileVerticalMargin)
                        .frame(
                            minWidth: ToyboxMetrics.dockIconButtonWidth,
                            minHeight: ToyboxMetrics.dockButtonHeight
                        )
                }
            }
        }
    }

    private func symbol(_ destination: AppDestination, theme: ToyboxTheme) -> some View {
        // The tile follows the scaled glyph so the fixed default 34pt tile
        // does not clip it; the 13pt inset keeps 34pt at default `.large`.
        let tileSize = scaledIconSize + (ToyboxMetrics.dockIconTileSize - ToyboxMetrics.dockIconSize)
        return Image(systemName: destination.systemImage)
            .font(ToyboxType.rubik(ToyboxMetrics.dockIconSize, weight: .extraBold))
            .foregroundStyle(theme.textOnCandy)
            .frame(width: tileSize, height: tileSize)
            .background(
                RoundedRectangle(cornerRadius: ToyboxMetrics.chipRadius)
                    .fill(destination.toyboxCandy.color)
            )
            .accessibilityHidden(true)
    }

    private func dockButton(
        _ destination: AppDestination,
        theme: ToyboxTheme,
        @ViewBuilder label: () -> some View
    ) -> some View {
        let isSelected = destination == selection
        return Button {
            onSelect(destination)
        } label: {
            label()
                .foregroundStyle(isSelected ? theme.selectedText : theme.ink)
                .background {
                    if isSelected {
                        RoundedRectangle(
                            cornerRadius: ToyboxMetrics.dockButtonRadius,
                            style: .circular
                        )
                        .fill(theme.selectedFill)
                    }
                }
                .contentShape(
                    RoundedRectangle(cornerRadius: ToyboxMetrics.dockButtonRadius, style: .circular)
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(destination.accessibilityIdentifier)
        .accessibilityLabel(destination.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        #if os(macOS)
            .help(destination.title)
            .keyboardShortcut(
                KeyEquivalent(Character(String(destination.shortcutDigit))),
                modifiers: .command
            )
        #endif
    }
}
