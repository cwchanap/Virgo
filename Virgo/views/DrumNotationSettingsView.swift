//
//  DrumNotationSettingsView.swift
//  Virgo
//
//  Settings > Drum notation: where each drum sits on the staff.
//

import SwiftUI

struct DrumNotationSettingsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var settings: DrumNotationSettingsManager
    @State private var move: DrumStaffMove?
    @State private var asksToReset = false

    private let layout: SettingsLayout
    private let onBack: () -> Void

    /// `move` is for previews and renders.
    init(
        layout: SettingsLayout,
        userDefaults: UserDefaults = .standard,
        move: DrumStaffMove? = nil,
        onBack: @escaping () -> Void
    ) {
        self.layout = layout
        self.onBack = onBack
        _settings = StateObject(wrappedValue: DrumNotationSettingsManager(userDefaults: userDefaults))
        _move = State(initialValue: move)
    }

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }
    /// Low and narrow windows have no room for the bar under the staff.
    private var hasBarUnderStaff: Bool { layout.isSplit && !layout.isShort }

    var body: some View {
        SettingsPanel(
            title: "Drum notation",
            subtitle: "Drag a drum up or down.",
            layout: layout,
            onBack: onBack,
            banner: hasBarUnderStaff ? nil : move.map(bar),
            accessory: { resetButton },
            content: {
                DrumStaffEditor(
                    width: layout.contentWidth,
                    position: settings.getNotePosition,
                    move: $move,
                    onMove: { settings.setNotePosition($1, for: $0) }
                )
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                if hasBarUnderStaff {
                    ZStack { move.map(bar) }
                        .frame(maxWidth: .infinity)
                        .frame(height: 62)
                }
            }
        )
        .toyboxConfirmation(
            isPresented: $asksToReset,
            title: "Reset drum notation?",
            message: "Every drum goes back to its default place on the staff.",
            confirmLabel: "Reset",
            confirmSystemImage: "arrow.clockwise",
            isCompactWidth: !layout.isSplit,
            confirmAccessibilityIdentifier: "drumNotationResetConfirm",
            cancelAccessibilityIdentifier: "drumNotationResetCancel",
            onConfirm: settings.resetToDefaults
        )
    }

    @ViewBuilder
    private var resetButton: some View {
        Group {
            if layout.hasSubtitleInTitleRow {
                ToyboxOutlineButton("Reset all…", systemImage: "arrow.clockwise") { asksToReset = true }
            } else {
                ToyboxRoundIconButton(systemImage: "arrow.clockwise", accessibilityLabel: "Reset all…") {
                    asksToReset = true
                }
            }
        }
        .accessibilityIdentifier("drumNotationReset")
    }

    /// What is moving, and where to.
    private func bar(_ move: DrumStaffMove) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.up.and.down")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(theme.textOnCandy)
                .frame(width: 40, height: 40)
                .background(ToyboxCandy.sun.color, in: RoundedRectangle(cornerRadius: 13, style: .circular))
            ToyboxDrumPicture(drum: move.drum)
            Text(move.drum.displayName)
                .font(ToyboxType.button)
                .foregroundStyle(theme.ink)
            Text(move.position.displayName)
                .font(ToyboxType.rubik(14, weight: .bold))
                .foregroundStyle(theme.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: ToyboxMetrics.chipHeight)
                .background(
                    theme.card, in: RoundedRectangle(cornerRadius: ToyboxMetrics.chipRadius, style: .circular)
                )
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, layout.isSplit ? 16 : 4)
        .frame(maxHeight: .infinity)
        .background(theme.neutralChip, in: RoundedRectangle(cornerRadius: 18, style: .circular))
    }
}
