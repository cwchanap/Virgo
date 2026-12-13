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
    private let isSelected: Bool
    private let onActivate: () -> Void
    private let leading: Leading
    private let trailing: Trailing

    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        onActivate: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isSelected = isSelected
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
                Spacer(minLength: 0)
                trailing
                    .foregroundStyle(isSelected ? theme.selectedText : theme.ink)
            }
            .padding(EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 14))
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .toyboxSlab(
                fill: isSelected ? theme.selectedFill : theme.card,
                outlineColor: theme.outline,
                outlineWidth: ToyboxMetrics.outlineWidth,
                cornerRadius: ToyboxMetrics.smallCardRadius,
                shadowOffset: isSelected ? ToyboxMetrics.smallShadow : ToyboxMetrics.noShadow
            )
            // INSIDE the button label: the entire 68pt rounded slab is tappable.
            .contentShape(RoundedRectangle(cornerRadius: ToyboxMetrics.smallCardRadius))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(subtitle.map { "\(title), \($0)" } ?? title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
    }
}

extension ToyboxSelectableRow where Leading == EmptyView {
    /// Row with only a trailing accessory — no leading badge.
    init(
        title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        onActivate: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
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
        isSelected: Bool,
        onActivate: @escaping () -> Void,
        @ViewBuilder leading: () -> Leading
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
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
        isSelected: Bool,
        onActivate: @escaping () -> Void
    ) {
        self.init(
            title: title,
            subtitle: subtitle,
            isSelected: isSelected,
            onActivate: onActivate,
            leading: { EmptyView() },
            trailing: { EmptyView() }
        )
    }
}
