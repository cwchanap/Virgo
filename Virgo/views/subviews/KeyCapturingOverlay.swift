//
//  KeyCapturingOverlay.swift
//  Virgo
//
//  Created by Claude Code on 9/8/2025.
//

import SwiftUI

extension InputSettingsView {
    var keyCapturingOverlay: some View {
        ZStack {
            Palette.stage.opacity(0.85)
                .ignoresSafeArea()

            // Cancel stays in sight in a low window, where the rest scrolls.
            ViewThatFits(in: .vertical) {
                VStack(spacing: 20) {
                    capturePrompt(hasIcon: true)
                    cancelCaptureButton
                }
                VStack(spacing: 4) {
                    capturePrompt(hasIcon: false)
                    cancelCaptureButton
                }
                VStack(spacing: 4) {
                    ScrollView { capturePrompt(hasIcon: false).frame(maxWidth: .infinity) }
                    cancelCaptureButton
                }
            }
            .padding(8)
        }
        .onAppear {
            #if os(macOS)
            startKeyEventMonitoring()
            #endif
        }
        .onDisappear {
            #if os(macOS)
            stopKeyEventMonitoring()
            #endif
        }
    }

    private var cancelCaptureButton: some View {
        Button {
            cancelKeyCapture()
        } label: {
            Text("Cancel")
                .frame(minWidth: 66, minHeight: ToyboxMetrics.minTouchTarget)
                .contentShape(Rectangle())
        }
        .foregroundColor(Palette.chalkMuted)
    }

    private func capturePrompt(hasIcon: Bool) -> some View {
        VStack(spacing: hasIcon ? 20 : 4) {
            if hasIcon {
                Image(systemName: "keyboard.badge.ellipsis")
                    .font(.system(size: 60))
                    .foregroundColor(Palette.vermillion)
            }

            Text("Press any key")
                .font(.title)
                .fontWeight(.semibold)
                .foregroundColor(Palette.chalk)

            if let drumType = selectedDrumType {
                VStack(spacing: hasIcon ? 8 : 2) {
                    HStack {
                        Text(drumType.symbol)
                            .font(.title2)
                        Text(drumType.displayName)
                            .font(.title3)
                            .fontWeight(.medium)
                    }
                    .foregroundColor(Palette.chalk)

                    Text("for \(drumType.description)")
                        .font(.body)
                        .foregroundColor(Palette.chalkMuted)
                }
            }
        }
    }
}
