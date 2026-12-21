// Virgo/components/Toybox/Previews/ToyboxFeedbackGallerySection.swift
#if DEBUG
import SwiftUI

/// Task 5 feedback gallery section: flat chips/status label, the pink alert
/// bar, empty-state cards, and the confirmation card in its three plan states
/// (default cancel, custom cancel, disabled confirm). Rendered by
/// `ToyboxGallery` and rasterized by `ToyboxFeedbackAndConfirmationTests`.
/// Deterministic: fixed strings, no-op actions.
struct ToyboxFeedbackGallerySection: View {
    @Environment(\.colorScheme) private var colorScheme

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: ToyboxMetrics.defaultColumnSpacing) {
            chipSection
            alertSection
            emptyStateSection
            confirmationSection
        }
    }

    // MARK: - Chips & status

    private var chipSection: some View {
        feedbackCard("Chips & status") {
            HStack(spacing: 12) {
                ToyboxChip("140 BPM")
                ToyboxChip("Medium 50", systemImage: "metronome", style: .candy(Difficulty.medium.toyboxCandy))
                ToyboxChip(PracticeSettingsService.speedReadout(speed: 0.75, baseBPM: 140), style: .card)
                ToyboxStatusLabel("Downloaded", systemImage: "checkmark.circle.fill")
            }
        }
    }

    // MARK: - Alert bar

    private var alertSection: some View {
        feedbackCard("Alert bar") {
            ToyboxAlertBar(
                title: "Chart conflict",
                message: "A chart for this difficulty already exists on the server. Trying again will replace it.",
                actionLabel: "Try again",
                onAction: {}
            )
        }
    }

    // MARK: - Empty states

    private var emptyStateSection: some View {
        feedbackCard("Empty states") {
            HStack(alignment: .center, spacing: ToyboxMetrics.defaultColumnSpacing) {
                ToyboxEmptyStateCard(
                    title: "No songs yet",
                    message: "Import a DTX or browse the server catalog.",
                    systemImage: "music.note",
                    actionLabel: "Browse server",
                    onAction: {}
                )
                ToyboxEmptyStateCard(
                    title: "Nothing on the server yet",
                    message: "Pull to refresh the catalog later.",
                    systemImage: "tray",
                    actionLabel: "Refresh",
                    actionStyle: .outline,
                    onAction: {}
                )
            }
        }
    }

    // MARK: - Confirmation card

    private var confirmationSection: some View {
        feedbackCard("Confirmation card") {
            HStack(alignment: .top, spacing: ToyboxMetrics.defaultColumnSpacing) {
                confirmationTile("Default cancel") {
                    ToyboxConfirmationCard(
                        title: "Delete song?",
                        message: "This removes the song and its audio from your library.",
                        confirmLabel: "Delete",
                        onCancel: {},
                        onConfirm: {}
                    )
                }
                confirmationTile("Custom cancel") {
                    ToyboxConfirmationCard(
                        title: "Delete song?",
                        message: "This removes the song and its audio from your library.",
                        confirmLabel: "Delete",
                        cancelLabel: "Keep song",
                        onCancel: {},
                        onConfirm: {}
                    )
                }
            }
            confirmationTile("Disabled confirm — cancel stays enabled") {
                ToyboxConfirmationCard(
                    title: "Delete song?",
                    message: "Confirm is disabled while the song is still playing.",
                    confirmLabel: "Delete",
                    isConfirmDisabled: true,
                    onCancel: {},
                    onConfirm: {}
                )
            }
        }
    }

    private func confirmationTile<Sample: View>(
        _ name: String,
        @ViewBuilder sample: () -> Sample
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            sample()
                .frame(width: ToyboxMetrics.confirmCardWidth, alignment: .leading)
            Text(name)
                .font(ToyboxType.caption)
                .foregroundStyle(theme.mutedText)
        }
    }

    // MARK: - Chrome

    private func feedbackCard<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .toyboxUppercaseLabel(ToyboxType.label, tracking: ToyboxType.labelTracking)
                .foregroundStyle(theme.mutedText)
            content()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .toyboxSlab()
    }
}

// 1280pt wide: the side-by-side 440pt confirmation cards fit without clipping.
#Preview("Feedback & Dialog — Light") {
    ScrollView {
        ToyboxFeedbackGallerySection()
            .padding(24)
    }
    .toyboxSurface()
    .frame(width: 1280, height: 1200)
    .environment(\.colorScheme, .light)
}

#Preview("Feedback & Dialog — Dark") {
    ScrollView {
        ToyboxFeedbackGallerySection()
            .padding(24)
    }
    .toyboxSurface()
    .frame(width: 1280, height: 1200)
    .environment(\.colorScheme, .dark)
}
#endif
