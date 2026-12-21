// Virgo/components/Toybox/Previews/ToyboxActionsGallerySection.swift
#if DEBUG
import SwiftUI

/// Task 3 actions gallery section: slab cards (standard + compact) and the four
/// shared button variants in resting, pressed (`previewPressed`) and disabled
/// states, with icons & labels. Rendered by `ToyboxGallery` and rasterized by
/// `ToyboxActionsTests`. Deterministic: every sample uses fixed strings and
/// forced-state flags, never live interaction.
struct ToyboxActionsGallerySection: View {
    @Environment(\.colorScheme) private var colorScheme

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: ToyboxMetrics.defaultColumnSpacing) {
            cardSection
            inkPillSection
            outlineSection
            roundIconSection
            destructiveSection
        }
    }

    // MARK: - Cards

    private var cardSection: some View {
        actionsCard("Slab cards") {
            HStack(alignment: .top, spacing: 26) {
                stateTile("Card 26/6") {
                    ToyboxCard {
                        sampleCardText("Standard")
                    }
                    .frame(width: 220)
                }
                stateTile("Compact 22/4") {
                    ToyboxCard(
                        cornerRadius: ToyboxMetrics.smallCardRadius,
                        shadowOffset: ToyboxMetrics.smallShadow,
                        padding: 16
                    ) {
                        sampleCardText("Compact")
                    }
                    .frame(width: 220)
                }
                stateTile("Dashed unavailable") {
                    ToyboxCard(
                        cornerRadius: ToyboxMetrics.smallCardRadius,
                        shadowOffset: ToyboxMetrics.noShadow,
                        padding: 16,
                        isDashed: true
                    ) {
                        sampleCardText("No chart")
                    }
                    .frame(width: 220)
                }
            }
        }
    }

    private func sampleCardText(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(ToyboxType.cardTitle)
            Text("Thunder Beat — 140 BPM").font(ToyboxType.caption).foregroundStyle(theme.mutedText)
        }
    }

    // MARK: - Buttons

    private var inkPillSection: some View {
        actionsCard("Ink pill — primary") {
            HStack(spacing: 18) {
                stateTile("Resting") { ToyboxInkPillButton("Play", systemImage: "play.fill") {} }
                stateTile("Pressed") {
                    ToyboxInkPillButton("Play", systemImage: "play.fill", previewPressed: true) {}
                }
                stateTile("Disabled") { ToyboxInkPillButton("Play") {}.disabled(true) }
            }
        }
    }

    private var outlineSection: some View {
        actionsCard("Outline — secondary") {
            HStack(spacing: 18) {
                stateTile("Resting 48") { ToyboxOutlineButton("Retry", systemImage: "arrow.clockwise") {} }
                stateTile("Pressed") {
                    ToyboxOutlineButton("Retry", systemImage: "arrow.clockwise", previewPressed: true) {}
                }
                stateTile("Disabled") { ToyboxOutlineButton("Retry") {}.disabled(true) }
                stateTile("Compact 44") {
                    ToyboxOutlineButton("Edit", minHeight: ToyboxMetrics.minTouchTarget) {}
                }
                stateTile("Shadowed") {
                    ToyboxOutlineButton("Save", shadowOffset: ToyboxMetrics.smallShadow) {}
                }
            }
        }
    }

    private var roundIconSection: some View {
        actionsCard("Round icon") {
            HStack(spacing: 18) {
                stateTile("Resting") {
                    ToyboxRoundIconButton(
                        systemImage: "arrow.counterclockwise",
                        accessibilityLabel: "Restart"
                    ) {}
                }
                stateTile("Pressed") {
                    ToyboxRoundIconButton(
                        systemImage: "arrow.counterclockwise",
                        accessibilityLabel: "Restart",
                        previewPressed: true
                    ) {}
                }
                stateTile("Disabled") {
                    ToyboxRoundIconButton(systemImage: "arrow.counterclockwise", accessibilityLabel: "Restart") {}
                        .disabled(true)
                }
                stateTile("Prominent") {
                    ToyboxRoundIconButton(systemImage: "pause.fill", accessibilityLabel: "Pause", prominent: true) {}
                }
                stateTile("Prominent pressed") {
                    ToyboxRoundIconButton(
                        systemImage: "pause.fill",
                        accessibilityLabel: "Pause",
                        prominent: true,
                        previewPressed: true
                    ) {}
                }
                stateTile("Custom icon") {
                    ToyboxRoundIconButton(
                        accessibilityLabel: "Metronome click",
                        diameter: 52,
                        prominent: true,
                        action: {},
                        icon: { Image(systemName: "metronome.fill") }
                    )
                }
            }
        }
    }

    private var destructiveSection: some View {
        actionsCard("Destructive — asks first") {
            HStack(spacing: 18) {
                stateTile("Resting") { ToyboxDestructiveButton("Delete song…") {} }
                stateTile("Pressed") { ToyboxDestructiveButton("Delete song…", previewPressed: true) {} }
                stateTile("Disabled") { ToyboxDestructiveButton("Delete song…") {}.disabled(true) }
            }
        }
    }

    // MARK: - Chrome

    private func stateTile<Sample: View>(_ name: String, @ViewBuilder sample: () -> Sample) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sample()
            Text(name)
                .font(ToyboxType.caption)
                .foregroundStyle(theme.mutedText)
        }
        .padding(.bottom, ToyboxMetrics.sheetShadow)
    }

    private func actionsCard<Content: View>(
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

#Preview("Actions — Light") {
    ScrollView {
        ToyboxActionsGallerySection()
            .padding(24)
    }
    .toyboxSurface()
    .frame(width: 1280, height: 1000)
    .environment(\.colorScheme, .light)
}

#Preview("Actions — Dark") {
    ScrollView {
        ToyboxActionsGallerySection()
            .padding(24)
    }
    .toyboxSurface()
    .frame(width: 1280, height: 1000)
    .environment(\.colorScheme, .dark)
}
#endif
