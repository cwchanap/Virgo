// Virgo/components/Toybox/ToyboxButtons.swift
import SwiftUI

private struct ToyboxParentFadesDisabledControlsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True when an ancestor already fades the whole control group, so a
    /// disabled control must not apply its own second dim.
    var toyboxParentFadesDisabledControls: Bool {
        get { self[ToyboxParentFadesDisabledControlsKey.self] }
        set { self[ToyboxParentFadesDisabledControlsKey.self] = newValue }
    }
}

// MARK: - Ink Pill (primary action)

/// Toybox primary "ink pill": selected ink fill, selected text, 3pt outline and
/// a 4pt hard shadow the press consumes by shifting into its footprint. All
/// slab geometry is owned by `.toyboxSlab(...)` — this style only picks values.
struct ToyboxInkPillButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.toyboxParentFadesDisabledControls) private var parentFadesDisabledControls

    /// Matches the mockup confirm width (140pt) while still expanding for
    /// longer localized labels; clamped to the 44pt touch target.
    var minWidth: CGFloat = ToyboxMetrics.minTouchTarget
    /// Default matches today's pill (48pt); the Start hero pill overrides to 84pt.
    /// Clamped up to the 44pt touch target by `resolvedMinHeight`.
    var minHeight: CGFloat = ToyboxMetrics.pillHeight
    /// Hard shadow the press consumes; default matches today's pill (4pt).
    var shadowOffset: CGFloat = ToyboxMetrics.smallShadow
    /// Forces the pressed appearance without a real press (gallery/tests only).
    var previewPressed: Bool = false

    var resolvedMinHeight: CGFloat {
        max(minHeight, ToyboxMetrics.minTouchTarget)
    }

    func makeBody(configuration: Configuration) -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let pressed = (configuration.isPressed && isEnabled) || previewPressed
        let resolvedHeight = resolvedMinHeight
        return configuration.label
            .font(ToyboxType.button)
            .foregroundStyle(theme.selectedText)
            .padding(.horizontal, 20)
            // minWidth guarantees a >= 44x44 actionable area even for an
            // iconless one-glyph label.
            .frame(minWidth: max(minWidth, ToyboxMetrics.minTouchTarget), minHeight: resolvedHeight)
            .toyboxSlab(
                fill: theme.selectedFill,
                outlineColor: theme.outline,
                outlineWidth: ToyboxMetrics.outlineWidth,
                // Half the resolved height: 24pt at the 48pt default (unchanged),
                // 42pt for the 84pt Start pill.
                cornerRadius: resolvedHeight / 2,
                shadowOffset: isEnabled ? shadowOffset : ToyboxMetrics.noShadow,
                isPressed: pressed
            )
            .opacity(isEnabled || parentFadesDisabledControls ? 1 : 0.45)
    }
}

/// Convenience ink pill with the mockup's `HStack(spacing: 8)` icon/label pairing.
struct ToyboxInkPillButton: View {
    private let title: String
    private let systemImage: String?
    private let minWidth: CGFloat
    private let minHeight: CGFloat
    private let shadowOffset: CGFloat
    private let previewPressed: Bool
    private let action: () -> Void

    init(
        _ title: String,
        systemImage: String? = nil,
        minWidth: CGFloat = ToyboxMetrics.minTouchTarget,
        minHeight: CGFloat = ToyboxMetrics.pillHeight,
        shadowOffset: CGFloat = ToyboxMetrics.smallShadow,
        previewPressed: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.minWidth = minWidth
        self.minHeight = minHeight
        self.shadowOffset = shadowOffset
        self.previewPressed = previewPressed
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            ToyboxIconLabel(title: title, systemImage: systemImage, spacing: 8)
        }
        .buttonStyle(
            ToyboxInkPillButtonStyle(
                minWidth: minWidth,
                minHeight: minHeight,
                shadowOffset: shadowOffset,
                previewPressed: previewPressed
            )
        )
    }
}

// MARK: - Outline (secondary action)

/// Toybox outline button: card fill, ink label, 3pt outline. Shadowed variants
/// press by shifting into the shadow footprint; flat variants (the default,
/// `shadowOffset: 0`) press by tinting `theme.neutralChip` — either way zero
/// parent layout reflow.
struct ToyboxOutlineButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.toyboxParentFadesDisabledControls) private var parentFadesDisabledControls

    /// Clamped up to `ToyboxMetrics.minTouchTarget` by `resolvedMinHeight`.
    var minHeight: CGFloat = ToyboxMetrics.pillHeight
    /// Matches the mockup cancel width (120pt) while still expanding for
    /// longer localized labels.
    var minWidth: CGFloat = ToyboxMetrics.minTouchTarget
    /// Foundations default is flat; pass `ToyboxMetrics.smallShadow` for shadowed screens.
    var shadowOffset: CGFloat = ToyboxMetrics.noShadow
    var previewPressed: Bool = false

    var resolvedMinHeight: CGFloat {
        max(minHeight, ToyboxMetrics.minTouchTarget)
    }

    private var compact: Bool {
        resolvedMinHeight <= ToyboxMetrics.minTouchTarget
    }

    func makeBody(configuration: Configuration) -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let resolved = resolvedMinHeight
        let pressed = (configuration.isPressed && isEnabled) || previewPressed
        let shiftPressed = pressed && shadowOffset > 0
        let chipPressed = pressed && shadowOffset == 0
        return configuration.label
            .font(compact ? ToyboxType.rubik(14, weight: .extraBold) : ToyboxType.button)
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 20)
            .frame(minWidth: max(minWidth, ToyboxMetrics.minTouchTarget), minHeight: resolved)
            .toyboxSlab(
                fill: chipPressed ? theme.neutralChip : theme.card,
                outlineColor: theme.outline,
                outlineWidth: ToyboxMetrics.outlineWidth,
                cornerRadius: resolved / 2,
                shadowOffset: shadowOffset,
                isPressed: shiftPressed
            )
            .opacity(isEnabled || parentFadesDisabledControls ? 1 : 0.45)
    }
}

/// Convenience outline button with the mockup's `HStack(spacing: 8)` pairing.
struct ToyboxOutlineButton: View {
    private let title: String
    private let systemImage: String?
    private let minHeight: CGFloat
    private let minWidth: CGFloat
    private let shadowOffset: CGFloat
    private let previewPressed: Bool
    private let action: () -> Void

    init(
        _ title: String,
        systemImage: String? = nil,
        minHeight: CGFloat = ToyboxMetrics.pillHeight,
        minWidth: CGFloat = ToyboxMetrics.minTouchTarget,
        shadowOffset: CGFloat = ToyboxMetrics.noShadow,
        previewPressed: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.minHeight = minHeight
        self.minWidth = minWidth
        self.shadowOffset = shadowOffset
        self.previewPressed = previewPressed
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            ToyboxIconLabel(title: title, systemImage: systemImage, spacing: 8)
        }
        .buttonStyle(
            ToyboxOutlineButtonStyle(
                minHeight: minHeight,
                minWidth: minWidth,
                shadowOffset: shadowOffset,
                previewPressed: previewPressed
            )
        )
    }
}

// MARK: - Round icon

/// Toybox round icon button: circular slab at least 44pt. `prominent` swaps to
/// the selected ink fill (Pause-style primary round button).
struct ToyboxRoundIconButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.toyboxParentFadesDisabledControls) private var parentFadesDisabledControls

    /// Clamped up to `ToyboxMetrics.minTouchTarget` by `resolvedDiameter`.
    var diameter: CGFloat = ToyboxMetrics.pillHeight
    var prominent: Bool = false
    var shadowOffset: CGFloat = ToyboxMetrics.noShadow
    var previewPressed: Bool = false

    var resolvedDiameter: CGFloat {
        max(diameter, ToyboxMetrics.minTouchTarget)
    }

    func makeBody(configuration: Configuration) -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let resolved = resolvedDiameter
        let pressed = (configuration.isPressed && isEnabled) || previewPressed
        let shiftPressed = pressed && shadowOffset > 0
        let flatPressed = pressed && shadowOffset == 0
        return configuration.label
            .font(ToyboxType.button)
            .foregroundStyle(prominent ? theme.selectedText : theme.ink)
            .frame(width: resolved, height: resolved)
            .toyboxSlab(
                fill: prominent ? theme.selectedFill : (flatPressed ? theme.neutralChip : theme.card),
                outlineColor: theme.outline,
                outlineWidth: ToyboxMetrics.outlineWidth,
                cornerRadius: resolved / 2,
                shadowOffset: shadowOffset,
                isPressed: shiftPressed
            )
            .opacity(
                isEnabled || parentFadesDisabledControls ? (flatPressed && prominent ? 0.85 : 1) : 0.45
            )
    }
}

/// Convenience round icon button. The explicit `accessibilityLabel` is
/// required — icon-only buttons must never reach VoiceOver unnamed, and on
/// macOS the same string is the hover tooltip (AXHelp).
struct ToyboxRoundIconButton<Icon: View>: View {
    private let icon: Icon
    private let accessibilityLabel: String
    private let diameter: CGFloat
    private let prominent: Bool
    private let shadowOffset: CGFloat
    private let previewPressed: Bool
    private let action: () -> Void

    init(
        accessibilityLabel: String,
        diameter: CGFloat = ToyboxMetrics.pillHeight,
        prominent: Bool = false,
        shadowOffset: CGFloat = ToyboxMetrics.noShadow,
        previewPressed: Bool = false,
        action: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon
    ) {
        self.icon = icon()
        self.accessibilityLabel = accessibilityLabel
        self.diameter = diameter
        self.prominent = prominent
        self.shadowOffset = shadowOffset
        self.previewPressed = previewPressed
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            icon
        }
        .buttonStyle(
            ToyboxRoundIconButtonStyle(
                diameter: diameter,
                prominent: prominent,
                shadowOffset: shadowOffset,
                previewPressed: previewPressed
            )
        )
        .accessibilityLabel(accessibilityLabel)
        #if os(macOS)
            .help(accessibilityLabel)
        #endif
    }
}

extension ToyboxRoundIconButton where Icon == Image {
    init(
        systemImage: String,
        accessibilityLabel: String,
        diameter: CGFloat = ToyboxMetrics.pillHeight,
        prominent: Bool = false,
        shadowOffset: CGFloat = ToyboxMetrics.noShadow,
        previewPressed: Bool = false,
        action: @escaping () -> Void
    ) {
        self.init(
            accessibilityLabel: accessibilityLabel,
            diameter: diameter,
            prominent: prominent,
            shadowOffset: shadowOffset,
            previewPressed: previewPressed,
            action: action
        ) {
            Image(systemName: systemImage)
        }
    }
}

// MARK: - Destructive text (asks first)

/// Toybox destructive action: plain underlined text — no slab, no fill, no
/// shadow. Never performs deletion itself; the caller presents confirmation.
struct ToyboxDestructiveButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.toyboxParentFadesDisabledControls) private var parentFadesDisabledControls

    var previewPressed: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let pressed = (configuration.isPressed && isEnabled) || previewPressed
        return configuration.label
            .font(ToyboxType.rubik(14, weight: .extraBold))
            .underline()
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 6)
            .frame(minWidth: ToyboxMetrics.minTouchTarget, minHeight: ToyboxMetrics.minTouchTarget)
            .contentShape(Rectangle())
            .opacity(isEnabled ? (pressed ? 0.65 : 1) : (parentFadesDisabledControls ? 1 : 0.45))
    }
}

/// Convenience destructive text button with a leading trash icon by default.
struct ToyboxDestructiveButton: View {
    private let title: String
    private let systemImage: String?
    private let previewPressed: Bool
    private let action: () -> Void

    init(
        _ title: String,
        systemImage: String? = "trash",
        previewPressed: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.previewPressed = previewPressed
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            ToyboxIconLabel(title: title, systemImage: systemImage, spacing: 6)
        }
        .buttonStyle(ToyboxDestructiveButtonStyle(previewPressed: previewPressed))
    }
}

// MARK: - Shared icon/label pairing

/// Icon + label pairing shared by the pill/outline/destructive convenience
/// buttons so leading icons and titles align identically to the mockup rows.
private struct ToyboxIconLabel: View {
    let title: String
    let systemImage: String?
    let spacing: CGFloat

    var body: some View {
        HStack(spacing: spacing) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(title)
        }
    }
}
