// Virgo/components/Toybox/Previews/ToyboxControlsGallerySection.swift
#if DEBUG
import SwiftUI

/// Task 4 controls gallery section: segmented control, sliders and pill
/// toggles in resting and disabled states with deterministic values. Rendered
/// by `ToyboxGallery` and rasterized by `ToyboxControlsTests`.
struct ToyboxControlsGallerySection: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var segmentSelection = "Downloaded"
    @State private var disabledSegmentSelection = "Server"
    @State private var dottedSelection = Difficulty.easy
    @State private var sliderMin = 0.0
    @State private var sliderMid = 60.0
    @State private var sliderMax = 100.0
    @State private var sliderDisabled = 30.0
    @State private var sliderTicked = 1.0
    @State private var toggleOn = true
    @State private var toggleOff = false
    @State private var toggleDisabled = false

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: ToyboxMetrics.defaultColumnSpacing) {
            segmentedSection
            sliderSection
            toggleSection
        }
    }

    // MARK: - Segmented

    private var segmentedSection: some View {
        controlsCard("Segmented — tabs") {
            HStack(spacing: 18) {
                stateTile("Selected / unselected") {
                    ToyboxSegmentedControl(
                        selection: $segmentSelection,
                        options: [
                            ToyboxSegmentOption(value: "Downloaded", label: "Downloaded"),
                            ToyboxSegmentOption(value: "Server", label: "Server")
                        ],
                        accessibilityLabel: "Chart source"
                    )
                }
                stateTile("Disabled") {
                    ToyboxSegmentedControl(
                        selection: $disabledSegmentSelection,
                        options: [
                            ToyboxSegmentOption(value: "Downloaded", label: "Downloaded"),
                            ToyboxSegmentOption(value: "Server", label: "Server")
                        ],
                        accessibilityLabel: "Chart source"
                    )
                    .disabled(true)
                }
            }
            stateTile("With colour dots") {
                ToyboxSegmentedControl(
                    selection: $dottedSelection,
                    options: [Difficulty.easy, .medium, .hard].map {
                        ToyboxSegmentOption(value: $0, label: $0.rawValue, dot: $0.toyboxCandy.color)
                    },
                    accessibilityLabel: "Difficulty"
                )
            }
        }
    }

    // MARK: - Sliders

    private var sliderSection: some View {
        controlsCard("Slider — grape fill to the knob") {
            HStack(alignment: .top, spacing: 18) {
                stateTile("Min 0") { sampleSlider($sliderMin) }
                stateTile("Mid 60") { sampleSlider($sliderMid) }
                stateTile("Max 100") { sampleSlider($sliderMax) }
                stateTile("Disabled") { sampleSlider($sliderDisabled).disabled(true) }
                stateTile("Ticked 100%") {
                    ToyboxSlider(
                        value: $sliderTicked,
                        range: 0.25...1.5,
                        step: 0.05,
                        ticks: [0.5, 0.75, 1.0, 1.25],
                        label: "Ticked slider"
                    )
                    .frame(width: 220)
                }
            }
        }
    }

    private func sampleSlider(_ value: Binding<Double>) -> some View {
        ToyboxSlider(value: value, range: 0...100, label: "Example slider")
            .frame(width: 220)
    }

    // MARK: - Toggles

    private var toggleSection: some View {
        controlsCard("Toggle — pill") {
            HStack(spacing: 18) {
                stateTile("On") {
                    ToyboxToggle(
                        onLabel: "Click on",
                        offLabel: "Click off",
                        systemImage: "metronome",
                        isOn: $toggleOn
                    )
                }
                stateTile("Off") {
                    ToyboxToggle(
                        onLabel: "Click on",
                        offLabel: "Click off",
                        systemImage: "metronome",
                        isOn: $toggleOff
                    )
                }
                stateTile("Disabled") {
                    ToyboxToggle(
                        onLabel: "Click on",
                        offLabel: "Click off",
                        systemImage: "metronome",
                        isOn: $toggleDisabled
                    )
                    .disabled(true)
                }
            }
        }
    }

    // MARK: - Chrome

    private func stateTile<Sample: View>(_ name: String, @ViewBuilder sample: () -> Sample) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            sample()
            Text(name)
                .font(ToyboxType.caption)
                .foregroundStyle(theme.mutedText)
        }
        .padding(.bottom, ToyboxMetrics.cardShadow)
    }

    private func controlsCard<Content: View>(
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

#Preview("Controls — Light") {
    ScrollView {
        ToyboxControlsGallerySection()
            .padding(24)
    }
    .toyboxSurface()
    .frame(width: 1280, height: 1000)
    .environment(\.colorScheme, .light)
}

#Preview("Controls — Dark") {
    ScrollView {
        ToyboxControlsGallerySection()
            .padding(24)
    }
    .toyboxSurface()
    .frame(width: 1280, height: 1000)
    .environment(\.colorScheme, .dark)
}
#endif
