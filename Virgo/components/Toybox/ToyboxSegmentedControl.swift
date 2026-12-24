// Virgo/components/Toybox/ToyboxSegmentedControl.swift
import SwiftUI

/// One selectable segment: a value plus its visible label.
struct ToyboxSegmentOption<Value: Hashable>: Identifiable {
    let value: Value
    let label: String
    /// Optional spoken label; defaults to the visible `label`.
    let accessibilityLabel: String?
    /// Optional identifier set on the segment's button.
    let accessibilityIdentifier: String?

    init(
        value: Value,
        label: String,
        accessibilityLabel: String? = nil,
        accessibilityIdentifier: String? = nil
    ) {
        self.value = value
        self.label = label
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityIdentifier = accessibilityIdentifier
    }

    var id: Value { value }
}

/// Toybox tablist from the foundations/songs/scores mockups: flat segments in a
/// 4pt-inset outlined shell (28pt shell radius, 22pt segment radius). Selected
/// segment takes the ink fill with extraBold text; unselected stays flat bold
/// ink. Selection is caller-owned via the binding.
struct ToyboxSegmentedControl<SelectionValue: Hashable>: View {
    @Binding var selection: SelectionValue
    let options: [ToyboxSegmentOption<SelectionValue>]
    var accessibilityLabel: String = ""

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        Group {
            if accessibilityLabel.isEmpty {
                shell(theme: theme)
            } else {
                // `.contain` keeps the segment buttons exposed as children —
                // a bare label would turn the shell into one opaque element.
                shell(theme: theme)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(accessibilityLabel)
            }
        }
        .opacity(isEnabled ? 1 : 0.45)
    }

    private func shell(theme: ToyboxTheme) -> some View {
        ViewThatFits(in: .horizontal) {
            singleRow(theme: theme)
            wrappedRows(theme: theme)
        }
        // strokeBorder draws INSIDE the frame, so the shell pads by outline +
        // inset: 3pt outline + 4pt inset = the exact 4pt visible gap between
        // the outline's inner edge and the selected segment pill.
        .padding(ToyboxMetrics.segmentedInset + ToyboxMetrics.outlineWidth)
        .toyboxSlab(
            fill: theme.card,
            outlineColor: theme.outline,
            outlineWidth: ToyboxMetrics.outlineWidth,
            cornerRadius: ToyboxMetrics.segmentedShellRadius,
            shadowOffset: ToyboxMetrics.noShadow
        )
    }

    private func singleRow(theme: ToyboxTheme) -> some View {
        HStack(spacing: ToyboxMetrics.segmentedGap) {
            ForEach(options) { option in
                segment(option, theme: theme)
            }
        }
    }

    private func wrappedRows(theme: ToyboxTheme) -> some View {
        let split = (options.count + 1) / 2
        return VStack(spacing: ToyboxMetrics.segmentedGap) {
            HStack(spacing: ToyboxMetrics.segmentedGap) {
                ForEach(Array(options.prefix(split))) { option in
                    segment(option, theme: theme)
                }
            }
            HStack(spacing: ToyboxMetrics.segmentedGap) {
                ForEach(Array(options.dropFirst(split))) { option in
                    segment(option, theme: theme)
                }
            }
        }
    }

    private func segment(
        _ option: ToyboxSegmentOption<SelectionValue>,
        theme: ToyboxTheme
    ) -> some View {
        let isSelected = option.value == selection
        let labelFont = ToyboxType.rubik(15, weight: isSelected ? .extraBold : .bold)
        return Button {
            selection = option.value
        } label: {
            Text(option.label)
                .font(labelFont)
                .foregroundStyle(isSelected ? theme.selectedText : theme.ink)
                .lineLimit(1)
                .padding(.horizontal, 18)
                .frame(minWidth: ToyboxMetrics.minTouchTarget, minHeight: ToyboxMetrics.segmentHeight)
                .background {
                    if isSelected {
                        // Radius == half the 44pt segment height: a true
                        // circular-style capsule, matching the mockup pill.
                        RoundedRectangle(cornerRadius: ToyboxMetrics.segmentRadius, style: .circular)
                            .fill(theme.selectedFill)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: ToyboxMetrics.segmentRadius, style: .circular))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.accessibilityLabel ?? option.label)
        .accessibilityIdentifier(option.accessibilityIdentifier ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
