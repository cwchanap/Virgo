//
//  DrumNotationSettingsView.swift
//  Virgo
//
//  Settings > Drum notation: where each drum sits on the staff.
//

import SwiftUI

struct DrumNotationSettingsView: View {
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

    private var bar: DrumMoveBar? {
        move.map { DrumMoveBar(move: $0, inset: layout.isSplit ? 16 : 4) }
    }

    var body: some View {
        SettingsPanel(
            title: "Drum notation",
            subtitle: "Drag a drum up or down.",
            layout: layout,
            onBack: onBack,
            banner: layout.hasRoomUnderStaves ? nil : bar,
            accessory: { resetButton },
            content: {
                DrumStaffEditor(
                    width: layout.contentWidth,
                    position: settings.getNotePosition,
                    move: $move,
                    onMove: { settings.setNotePosition($1, for: $0) }
                )
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                if layout.hasRoomUnderStaves {
                    ZStack { bar }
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
}
