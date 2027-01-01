// Virgo/components/Toybox/ToyboxFeedback.swift
import SwiftUI

// MARK: - Chip

/// Fill style for `ToyboxChip`: theme-neutral, theme card (header tempo chip),
/// a fixed candy hue, or the alert pink (VIRGO-39 row reason chip).
enum ToyboxChipStyle: Equatable {
    case neutral
    case card
    case candy(ToyboxCandy)
    /// Alert/conflict pink: `theme.alert` fill with `textOnCandy` text, and the
    /// warning icon is forced — pink always signals a conflict and never shows
    /// without it (design rule, same as `ToyboxAlertBar`).
    case alert
}

/// Toybox flat chip: rounded fill, NO outline, NO shadow — chips never look
/// like buttons. All color roles resolve through `ToyboxTheme.resolve(...)`.
struct ToyboxChip: View {
    @Environment(\.colorScheme) private var colorScheme

    private static let warningSymbol = "exclamationmark.triangle.fill"

    private let title: String
    private let systemImage: String?
    private let style: ToyboxChipStyle

    init(
        _ title: String,
        systemImage: String? = nil,
        style: ToyboxChipStyle = .neutral
    ) {
        self.title = title
        self.systemImage = systemImage
        self.style = style
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        HStack(spacing: 6) {
            if style == .alert {
                Image(systemName: Self.warningSymbol)
                    .accessibilityHidden(true)
            } else if let systemImage {
                Image(systemName: systemImage)
            }
            Text(title)
        }
        .font(ToyboxType.rubik(14, weight: .bold))
        .foregroundStyle(Self.foreground(style, theme: theme))
        .padding(.horizontal, 12)
        // minHeight, not fixed height: 32pt at default sizes, growing with
        // scaled text instead of clipping it.
        .padding(.vertical, 6)
        .frame(minHeight: ToyboxMetrics.chipHeight)
        .background(
            RoundedRectangle(cornerRadius: ToyboxMetrics.chipRadius)
                .fill(Self.background(style, theme: theme))
        )
    }

    private static func background(_ style: ToyboxChipStyle, theme: ToyboxTheme) -> Color {
        switch style {
        case .neutral: return theme.neutralChip
        case .card: return theme.card
        case .candy(let candy): return candy.color
        case .alert: return theme.alert
        }
    }

    private static func foreground(_ style: ToyboxChipStyle, theme: ToyboxTheme) -> Color {
        switch style {
        case .neutral, .card: return theme.ink
        // Candy and alert fills take dark ink in BOTH color schemes.
        case .candy, .alert: return theme.textOnCandy
        }
    }
}

// MARK: - Status label

/// Toybox flat status label: NO fill, NO outline, NO shadow — a bare
/// icon/text pairing ("✓ Downloaded") in ink, or muted when `isMuted`.
struct ToyboxStatusLabel: View {
    @Environment(\.colorScheme) private var colorScheme

    private let title: String
    private let systemImage: String?
    private let isMuted: Bool

    init(_ title: String, systemImage: String? = nil, isMuted: Bool = false) {
        self.title = title
        self.systemImage = systemImage
        self.isMuted = isMuted
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(title)
        }
        .font(ToyboxType.rubik(14, weight: .extraBold))
        .foregroundStyle(isMuted ? theme.mutedText : theme.ink)
    }
}

// MARK: - Alert bar

/// Toybox pink alert/conflict bar: `theme.alert` slab (no shadow), always
/// showing the warning icon. Title/message render in `textOnCandy` — dark ink
/// in BOTH color schemes — and wrap without clipping. The optional action is a
/// compact outline button.
struct ToyboxAlertBar: View {
    @Environment(\.colorScheme) private var colorScheme

    private static let warningSymbol = "exclamationmark.triangle.fill"

    private let title: String
    private let message: String
    private let actionLabel: String?
    private let actionSystemImage: String?
    private let onAction: (() -> Void)?

    init(
        title: String,
        message: String,
        actionLabel: String? = nil,
        actionSystemImage: String? = nil,
        onAction: (() -> Void)? = nil
    ) {
        self.title = title
        self.message = message
        self.actionLabel = actionLabel
        self.actionSystemImage = actionSystemImage
        self.onAction = onAction
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        // The action sits beside the text while the text keeps at least 200pt, under it otherwise.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) {
                warningIcon
                copy
                    .frame(idealWidth: 200, maxWidth: .infinity, alignment: .leading)
                actionButton
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 12) {
                    warningIcon
                    copy
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                actionButton
            }
        }
        .foregroundStyle(theme.textOnCandy)
        .padding(EdgeInsets(top: 8, leading: 14, bottom: 8, trailing: 10))
        .frame(minHeight: 60)
        .toyboxSlab(
            fill: theme.alert,
            outlineColor: theme.outline,
            outlineWidth: ToyboxMetrics.outlineWidth,
            cornerRadius: 20,
            shadowOffset: ToyboxMetrics.noShadow
        )
    }

    /// The warning icon is non-optional and not caller-overridable.
    private var warningIcon: some View {
        Image(systemName: Self.warningSymbol)
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(ToyboxType.rubik(15, weight: .extraBold))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
            Text(message)
                .font(ToyboxType.rubik(15, weight: .medium))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(message)
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        if let actionLabel, let onAction {
            ToyboxOutlineButton(
                actionLabel,
                systemImage: actionSystemImage,
                minHeight: ToyboxMetrics.minTouchTarget,
                action: onAction
            )
        }
    }
}

// MARK: - Empty state card

/// Trailing action style for `ToyboxEmptyStateCard`.
enum ToyboxEmptyStateActionStyle {
    case primary
    case outline
}

/// Toybox empty-state card: compact slab card with a flat icon badge, title +
/// muted message, and an optional trailing action.
struct ToyboxEmptyStateCard: View {
    @Environment(\.colorScheme) private var colorScheme

    private let title: String
    private let message: String
    private let systemImage: String?
    private let actionLabel: String?
    private let actionAccessibilityLabel: String?
    private let actionSystemImage: String?
    private let actionStyle: ToyboxEmptyStateActionStyle
    private let actionAccessibilityIdentifier: String?
    private let onAction: (() -> Void)?

    init(
        title: String,
        message: String,
        systemImage: String? = nil,
        actionLabel: String? = nil,
        actionAccessibilityLabel: String? = nil,
        actionSystemImage: String? = nil,
        actionStyle: ToyboxEmptyStateActionStyle = .primary,
        actionAccessibilityIdentifier: String? = nil,
        onAction: (() -> Void)? = nil
    ) {
        self.title = title
        self.message = message
        self.systemImage = systemImage
        self.actionLabel = actionLabel
        self.actionAccessibilityLabel = actionAccessibilityLabel
        self.actionSystemImage = actionSystemImage
        self.actionStyle = actionStyle
        self.actionAccessibilityIdentifier = actionAccessibilityIdentifier
        self.onAction = onAction
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        // States boards: 3pt outline, 22pt radius, NO hard shadow.
        ToyboxCard(
            cornerRadius: ToyboxMetrics.smallCardRadius,
            shadowOffset: ToyboxMetrics.noShadow,
            padding: 20
        ) {
            // The action sits beside the text while the text keeps at least 200pt, under it otherwise.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 16) {
                    badge(theme)
                    copy(theme)
                        .frame(idealWidth: 200, maxWidth: .infinity, alignment: .leading)
                    actionButton
                }
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .center, spacing: 16) {
                        badge(theme)
                        copy(theme)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    actionButton
                }
            }
        }
    }

    @ViewBuilder
    private func badge(_ theme: ToyboxTheme) -> some View {
        if let systemImage {
            RoundedRectangle(cornerRadius: 22)
                .fill(theme.neutralChip)
                .frame(width: 64, height: 64)
                .overlay {
                    Image(systemName: systemImage)
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(theme.ink)
                }
                .accessibilityHidden(true)
        }
    }

    private func copy(_ theme: ToyboxTheme) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(ToyboxType.rubik(19, weight: .extraBold))
                .foregroundStyle(theme.ink)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
            Text(message)
                .font(ToyboxType.rubik(14, weight: .medium))
                .foregroundStyle(theme.mutedText)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(message)
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        if let actionLabel, let onAction {
            switch actionStyle {
            case .primary:
                ToyboxInkPillButton(actionLabel, systemImage: actionSystemImage, action: onAction)
                    .accessibilityLabel(actionAccessibilityLabel ?? actionLabel)
                    .toyboxAccessibilityIdentifier(actionAccessibilityIdentifier)
            case .outline:
                ToyboxOutlineButton(actionLabel, systemImage: actionSystemImage, action: onAction)
                    .accessibilityLabel(actionAccessibilityLabel ?? actionLabel)
                    .toyboxAccessibilityIdentifier(actionAccessibilityIdentifier)
            }
        }
    }
}

extension View {
    /// Sets the identifier only when there is one: an empty one would override the caller's.
    @ViewBuilder
    func toyboxAccessibilityIdentifier(_ identifier: String?) -> some View {
        if let identifier {
            accessibilityIdentifier(identifier)
        } else {
            self
        }
    }
}
