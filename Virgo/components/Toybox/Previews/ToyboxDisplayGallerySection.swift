#if DEBUG
import SwiftUI

/// Task 7 display & header gallery section: screen headers (full + narrow),
/// the decorative sticker family, confetti, judgment badges, flat stat tiles,
/// and progress bars at min/mid/max. Rendered by `ToyboxGallery` and
/// rasterized by `ToyboxDisplayComponentsTests`. Deterministic: fixed strings,
/// no-op actions, no audio.
struct ToyboxDisplayGallerySection: View {
    @Environment(\.colorScheme) private var colorScheme

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: ToyboxMetrics.defaultColumnSpacing) {
            headersSection
            stickersSection
            confettiSection
            judgmentSection
            statTilesSection
            progressSection
        }
    }

    // MARK: - Screen headers

    private var headersSection: some View {
        displayCard("Screen headers") {
            VStack(alignment: .leading, spacing: 20) {
                ToyboxScreenHeader(title: "Pick a beat", subtitle: "3 songs ready")
                ToyboxScreenHeader(title: "Pick a beat", subtitle: "128,450 points", isNarrow: true)
            }
        }
    }

    // MARK: - Stickers

    private var stickersSection: some View {
        displayCard("Stickers — decorative only, combo break stays flat") {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .center, spacing: 20) {
                    ToyboxSticker.virgo()
                    ToyboxSticker.virgo(compact: true)
                    ToyboxSticker.celebration("NEW HIGH SCORE!")
                    ToyboxSticker.bestScore(value: "128,450")
                    ToyboxSticker.bestScore(value: "128,450", compact: true)
                }
                HStack(alignment: .center, spacing: 20) {
                    ToyboxSticker.combo(count: 32)
                    ToyboxSticker.combo(count: 0, isBroken: true)
                }
            }
            .padding(.vertical, ToyboxMetrics.smallShadow + 2)
        }
    }

    // MARK: - Confetti

    private var confettiSection: some View {
        displayCard("Confetti — six fixed candy shapes") {
            ToyboxConfetti()
                .frame(width: 400, height: 240)
        }
    }

    // MARK: - Judgment badges

    private var judgmentSection: some View {
        displayCard("Judgment badges") {
            HStack(alignment: .center, spacing: 14) {
                ToyboxJudgmentBadge(accuracy: .perfect, detail: "±25 ms")
                ToyboxJudgmentBadge(accuracy: .great, detail: "±50 ms")
                ToyboxJudgmentBadge(accuracy: .good, detail: "±100 ms")
                ToyboxJudgmentBadge(accuracy: .miss)
            }
        }
    }

    // MARK: - Stat tiles

    private var statTilesSection: some View {
        displayCard("Stat tiles — flat, no outline, no shadow") {
            // The `.card`-surface tiles are white; a ground sub-panel keeps
            // their silhouettes visible in BOTH schemes instead of
            // white-on-white inside the white gallery card.
            HStack(alignment: .center, spacing: 14) {
                ToyboxStatTile(label: "Score", value: "48,250")
                ToyboxStatTile(label: "Accuracy", value: "94%")
                ToyboxStatTile(label: "Timing", value: "88%")
                ToyboxStatTile(label: "Max combo", value: "212×", surface: .neutral)
                ToyboxStatTile(label: "Best combo", value: "304×", surface: .neutral, size: .large)
                    .frame(width: 260, height: 110)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16).fill(theme.ground))
        }
    }

    // MARK: - Progress bars

    private var progressSection: some View {
        displayCard("Progress bars — min, mid, max") {
            VStack(alignment: .leading, spacing: 16) {
                progressRow(size: .regular, barWidth: 340)
                progressRow(size: .compact, barWidth: 260)
                HStack(spacing: 28) {
                    ToyboxProgressBar(value: 0.77, label: "Perfect", fill: ToyboxCandy.mint.color)
                        .frame(width: 340)
                    ToyboxProgressBar(value: 0.001, label: "Miss", fill: ToyboxCandy.tomato.color, minimumFill: 12)
                        .frame(width: 340)
                }
            }
        }
    }

    private func progressRow(size: ToyboxProgressBarSize, barWidth: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 28) {
            ToyboxProgressBar(value: 0.0, label: "Song progress", size: size)
                .frame(width: barWidth)
            ToyboxProgressBar(value: 0.45, label: "Song progress", size: size)
                .frame(width: barWidth)
            ToyboxProgressBar(value: 1.0, label: "Song progress", size: size)
                .frame(width: barWidth)
        }
    }

    // MARK: - Chrome

    private func displayCard<Content: View>(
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

// Previews open THIS section directly (the gallery stays the full-catalog
// container — the section remains mounted there).
#Preview("Display & Header — Light") {
    ScrollView {
        ToyboxDisplayGallerySection()
            .padding(ToyboxMetrics.defaultColumnSpacing)
    }
    .toyboxSurface()
    .frame(width: 1280, height: 1000)
    .environment(\.colorScheme, .light)
}

#Preview("Display & Header — Dark") {
    ScrollView {
        ToyboxDisplayGallerySection()
            .padding(ToyboxMetrics.defaultColumnSpacing)
    }
    .toyboxSurface()
    .frame(width: 1280, height: 1000)
    .environment(\.colorScheme, .dark)
}
#endif
