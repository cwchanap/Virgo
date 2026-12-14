// Virgo/components/Toybox/Previews/ToyboxFoundationsGallerySection.swift
#if DEBUG
import SwiftUI

/// Task 2 foundations gallery section: color roles, Rubik type roles, and the
/// slab shape treatments, all with deterministic sample values. Rendered by
/// `ToyboxGallery` and rasterized by `ToyboxDesignSystemTests`.
struct ToyboxFoundationsGallerySection: View {
    @Environment(\.colorScheme) private var colorScheme

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: ToyboxMetrics.defaultColumnSpacing) {
            colorSection
            typeSection
            shapeSection
        }
    }

    // MARK: - Color

    private var colorSection: some View {
        galleryCard("Color") {
            swatchRow(neutralSwatches[0..<5])
            swatchRow(neutralSwatches[5...])
            swatchRow(ToyboxCandy.allCases.map { candy in
                GallerySwatch(name: candy.displayName, fill: candy.color, text: theme.textOnCandy)
            })
            judgmentRow
        }
    }

    private var neutralSwatches: [GallerySwatch] {
        [
            GallerySwatch(name: "Ground", fill: theme.ground, text: theme.ink),
            GallerySwatch(name: "Card", fill: theme.card, text: theme.ink),
            GallerySwatch(name: "Ink", fill: theme.ink, text: theme.selectedText),
            GallerySwatch(name: "Muted", fill: theme.mutedText, text: theme.ink),
            GallerySwatch(name: "Outline", fill: theme.outline, text: theme.selectedText),
            GallerySwatch(name: "Unavailable", fill: theme.unavailableOutline, text: theme.ink),
            GallerySwatch(name: "Shadow", fill: theme.shadow, text: theme.selectedText),
            GallerySwatch(name: "Selected", fill: theme.selectedFill, text: theme.selectedText),
            GallerySwatch(name: "Chip", fill: theme.neutralChip, text: theme.ink),
            GallerySwatch(name: "Progress", fill: theme.progress, text: theme.textOnCandy),
            GallerySwatch(name: "Alert", fill: theme.alert, text: theme.textOnCandy)
        ]
    }

    private var judgmentRow: some View {
        HStack(spacing: 12) {
            ForEach([TimingAccuracy.perfect, .great, .good, .miss], id: \.self) { accuracy in
                Text(accuracy.toyboxLabel)
                    .font(ToyboxType.button)
                    .foregroundStyle(theme.textOnCandy)
                    .padding(.horizontal, 12)
                    .frame(height: ToyboxMetrics.chipHeight)
                    .background(
                        RoundedRectangle(cornerRadius: ToyboxMetrics.chipRadius)
                            .fill(accuracy.toyboxColor)
                    )
            }
        }
    }

    private func swatchRow(_ swatches: some RandomAccessCollection<GallerySwatch>) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(Array(swatches), id: \.name) { swatch in
                VStack(alignment: .leading, spacing: 12) {
                    Color.clear
                        .frame(width: 96, height: 56)
                        // Foundations mockup swatches are real slabs: 18pt
                        // radius, 3pt outline, 4pt hard shadow — so even the
                        // white Card swatch reads against the card gallery.
                        .toyboxSlab(
                            fill: swatch.fill,
                            cornerRadius: ToyboxMetrics.swatchRadius,
                            shadowOffset: ToyboxMetrics.smallShadow
                        )
                    Text(swatch.name)
                        .font(ToyboxType.caption)
                        .foregroundStyle(theme.mutedText)
                }
            }
        }
    }

    // MARK: - Type

    private var typeSection: some View {
        galleryCard("Type — Rubik") {
            VStack(alignment: .leading, spacing: 14) {
                specimen("Display 44/900") {
                    Text("Virgo Beat")
                        .font(ToyboxType.display)
                        .tracking(ToyboxType.displayTracking)
                }
                specimen("Card title 21/800") {
                    Text("Thunder Beat").font(ToyboxType.cardTitle)
                }
                specimen("Body 15/500") {
                    Text("Practice with a steady pulse.").font(ToyboxType.body)
                }
                specimen("Body strong 15/800") {
                    Text("Practice with a steady pulse.").font(ToyboxType.bodyStrong)
                }
                specimen("Caption 14/500") {
                    Text("Recorded today at 14:02").font(ToyboxType.caption)
                }
                specimen("Large score 40/900 tabular") {
                    Text("128").font(ToyboxType.largeScore)
                }
                specimen("Label 12/800 caps") {
                    Text("Song pieces")
                        .toyboxUppercaseLabel(ToyboxType.label, tracking: ToyboxType.labelTracking)
                }
                specimen("Button 16/800") {
                    Text("Start run").font(ToyboxType.button)
                }
                specimen("Stat label 10/800 caps") {
                    Text("Best combo")
                        .toyboxUppercaseLabel(ToyboxType.statLabel, tracking: ToyboxType.statLabelTracking)
                }
                weightRamp
            }
        }
    }

    private var weightRamp: some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            ForEach([ToyboxFontWeight.medium, .bold, .extraBold, .black], id: \.rawValue) { weight in
                Text("\(Int(weight.rawValue)) Rubik")
                    .font(ToyboxType.rubik(18, weight: weight))
            }
        }
    }

    private func specimen<Sample: View>(_ name: String, @ViewBuilder sample: () -> Sample) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(name)
                .toyboxUppercaseLabel(ToyboxType.statLabel, tracking: ToyboxType.statLabelTracking)
                .foregroundStyle(theme.mutedText)
                .frame(width: 230, alignment: .leading)
            sample()
        }
    }

    // MARK: - Shape

    private var shapeSection: some View {
        galleryCard("Shape") {
            HStack(alignment: .top, spacing: 26) {
                shapeTile("Card slab 6/6") {
                    slabSample(text: "Card", cornerRadius: ToyboxMetrics.cardRadius, shadow: ToyboxMetrics.cardShadow)
                }
                shapeTile("Small slab 4/4") {
                    slabSample(
                        text: "Small",
                        cornerRadius: ToyboxMetrics.smallCardRadius,
                        shadow: ToyboxMetrics.smallShadow
                    )
                }
                shapeTile("Pressed slab") {
                    slabSample(
                        text: "Pressed",
                        cornerRadius: ToyboxMetrics.cardRadius,
                        shadow: ToyboxMetrics.cardShadow,
                        isPressed: true
                    )
                }
                shapeTile("Dashed unavailable") {
                    slabSample(
                        text: "Off",
                        cornerRadius: ToyboxMetrics.smallCardRadius,
                        shadow: ToyboxMetrics.noShadow,
                        isDashed: true
                    )
                }
                shapeTile("Flat chip") {
                    Text("Flat")
                        .font(ToyboxType.button)
                        .foregroundStyle(theme.ink)
                        .padding(.horizontal, 16)
                        .frame(height: ToyboxMetrics.chipHeight)
                        .background(
                            RoundedRectangle(cornerRadius: ToyboxMetrics.chipRadius)
                                .fill(theme.neutralChip)
                        )
                }
            }
        }
    }

    private func slabSample(
        text: String,
        cornerRadius: CGFloat,
        shadow: CGFloat,
        isPressed: Bool = false,
        isDashed: Bool = false
    ) -> some View {
        Text(text)
            .font(ToyboxType.button)
            .foregroundStyle(theme.ink)
            .frame(width: 128, height: 72)
            .toyboxSlab(
                outlineColor: isDashed ? theme.unavailableOutline : nil,
                outlineWidth: isDashed ? ToyboxMetrics.dashedOutlineWidth : ToyboxMetrics.outlineWidth,
                cornerRadius: cornerRadius,
                shadowOffset: shadow,
                isPressed: isPressed,
                isDashed: isDashed
            )
    }

    // Room for the hard shadow below each sample so the offset never collides
    // with the row beneath; the 12pt gap keeps even the 6pt card shadow clear
    // of the caption text.
    private func shapeTile<Sample: View>(_ name: String, @ViewBuilder sample: () -> Sample) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sample()
            Text(name)
                .font(ToyboxType.caption)
                .foregroundStyle(theme.mutedText)
        }
        .padding(.bottom, ToyboxMetrics.sheetShadow)
    }

    // MARK: - Card chrome

    private func galleryCard<Content: View>(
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

private struct GallerySwatch: Identifiable {
    let name: String
    let fill: Color
    let text: Color

    var id: String { name }
}

#Preview("Foundations — Light") {
    ScrollView {
        ToyboxFoundationsGallerySection()
            .padding(24)
    }
    .toyboxSurface()
    .frame(width: 1280, height: 1000)
    .environment(\.colorScheme, .light)
}

#Preview("Foundations — Dark") {
    ScrollView {
        ToyboxFoundationsGallerySection()
            .padding(24)
    }
    .toyboxSurface()
    .frame(width: 1280, height: 1000)
    .environment(\.colorScheme, .dark)
}
#endif
