import SwiftUI

// MARK: - Selectable row

/// Toybox list row shared by the Scores and Settings screens: 68pt-tall
/// outlined slab, optional leading badge/trailing accessory, selection swaps
/// to the ink fill with selected text. The whole slab is one native Button —
/// activation fires on EVERY tap, even when the row is already selected
/// (re-activation is what re-opens the detail in `ToyboxListDetailFrame`).
struct ToyboxSelectableRow<Leading: View, Trailing: View>: View {
    @Environment(\.colorScheme) private var colorScheme

    private let title: String
    private let subtitle: String?
    /// Caller-supplied complete label; nil derives "title, subtitle". The
    /// built-in derivation cannot see meaningful trailing content (e.g. a
    /// best score), so rows with informative accessories pass it here.
    private let accessibilityLabelOverride: String?
    private let isSelected: Bool
    private let previewPressed: Bool
    private let onActivate: () -> Void
    private let leading: Leading
    private let trailing: Trailing

    init(
        title: String,
        subtitle: String? = nil,
        accessibilityLabel: String? = nil,
        isSelected: Bool,
        previewPressed: Bool = false,
        onActivate: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.accessibilityLabelOverride = accessibilityLabel
        self.isSelected = isSelected
        self.previewPressed = previewPressed
        self.onActivate = onActivate
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        Button(action: onActivate) {
            HStack(spacing: 12) {
                leading
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(ToyboxType.rubik(17, weight: .extraBold))
                        .lineLimit(1)
                        .foregroundStyle(isSelected ? theme.selectedText : theme.ink)
                    if let subtitle {
                        Text(subtitle)
                            .font(ToyboxType.rubik(13, weight: .medium))
                            .lineLimit(1)
                            .foregroundStyle(isSelected ? theme.selectedText : theme.mutedText)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing
                    .foregroundStyle(isSelected ? theme.selectedText : theme.ink)
            }
            // 6 + 48 + 6 stays under the 68pt minimum, so the row measures
            // EXACTLY 68pt tall with the 48pt leading visual (mockup height).
            .padding(EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 14))
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            // INSIDE the button label: the entire 68pt rounded slab is tappable.
            .contentShape(RoundedRectangle(cornerRadius: ToyboxMetrics.smallCardRadius))
        }
        .buttonStyle(ToyboxSelectableRowButtonStyle(isSelected: isSelected, previewPressed: previewPressed))
        .accessibilityLabel(
            accessibilityLabelOverride
                ?? subtitle.map { "\(title), \($0)" }
                ?? title
        )
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
    }
}

// MARK: - Row button style

/// The selectable row's slab treatment: selection owns fill/shadow, pressing
/// shifts a selected row into its 4pt shadow footprint or tints an unselected
/// row with `theme.neutralChip` — either way ZERO parent layout reflow.
struct ToyboxSelectableRowButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    var isSelected: Bool
    /// Forces the pressed appearance without a real press (gallery/tests only).
    var previewPressed: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let pressed = (configuration.isPressed || previewPressed) && isEnabled
        return configuration.label
            .toyboxSlab(
                fill: isSelected
                    ? theme.selectedFill
                    : (pressed ? theme.neutralChip : theme.card),
                outlineColor: theme.outline,
                outlineWidth: ToyboxMetrics.outlineWidth,
                cornerRadius: ToyboxMetrics.smallCardRadius,
                shadowOffset: isSelected ? ToyboxMetrics.smallShadow : ToyboxMetrics.noShadow,
                isPressed: pressed
            )
    }
}

extension ToyboxSelectableRow where Leading == EmptyView {
    /// Row with only a trailing accessory — no leading badge.
    init(
        title: String,
        subtitle: String? = nil,
        accessibilityLabel: String? = nil,
        isSelected: Bool,
        onActivate: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            accessibilityLabel: accessibilityLabel,
            isSelected: isSelected,
            onActivate: onActivate,
            leading: { EmptyView() },
            trailing: trailing
        )
    }
}

extension ToyboxSelectableRow where Trailing == EmptyView {
    /// Row with only a leading badge — no trailing accessory.
    init(
        title: String,
        subtitle: String? = nil,
        accessibilityLabel: String? = nil,
        isSelected: Bool,
        onActivate: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            accessibilityLabel: accessibilityLabel,
            isSelected: isSelected,
            onActivate: onActivate,
            leading: leading,
            trailing: { EmptyView() }
        )
    }
}

extension ToyboxSelectableRow where Leading == EmptyView, Trailing == EmptyView {
    /// Plain text row with no badges or accessories.
    init(
        title: String,
        subtitle: String? = nil,
        accessibilityLabel: String? = nil,
        isSelected: Bool,
        onActivate: @escaping () -> Void
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            accessibilityLabel: accessibilityLabel,
            isSelected: isSelected,
            onActivate: onActivate,
            leading: { EmptyView() },
            trailing: { EmptyView() }
        )
    }
}
