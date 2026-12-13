// Virgo/components/Toybox/ToyboxSlider.swift
import SwiftUI

/// Pure slider arithmetic shared by the drag gesture, accessibility actions and
/// unit tests — no SwiftUI state, safe to call on every platform.
enum ToyboxSliderMath {
    /// NaN and -infinity route to the lower bound, +infinity to the upper
    /// bound; everything else clamps into `range`.
    static func clamp(_ value: Double, to range: ClosedRange<Double>) -> Double {
        guard !value.isNaN else { return range.lowerBound }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    /// Clamps, then snaps to the nearest step anchored at `range.lowerBound`.
    /// Only a finite `step > 0` applies; the result is re-clamped so
    /// floating-point drift can never escape `range`.
    static func stepped(_ value: Double, in range: ClosedRange<Double>, step: Double?) -> Double {
        let clamped = clamp(value, to: range)
        guard let step, step.isFinite, step > 0 else { return clamped }
        let delta = clamped - range.lowerBound
        let rawSteps = delta.isFinite
            ? delta / step
            // The subtraction itself overflowed (e.g. -1e308...1e308); divide
            // each side first so the count stays finite.
            : (clamped / step) - (range.lowerBound / step)
        // A denormal-tiny step (e.g. 1e-309) overflows the step count itself;
        // keep the clamped value rather than an infinite result.
        let steps = rawSteps.rounded()
        guard steps.isFinite else { return clamped }
        // FMA keeps steps * step + lowerBound in one operation, so the product
        // never overflows before the offset is added (e.g. 2 * 1e308 - 1e308).
        let snapped = range.lowerBound.addingProduct(steps, step)
        guard !snapped.isNaN else { return clamped }
        return clamp(snapped, to: range)
    }

    /// 0...1 fraction of `value` inside `range`; degenerate ranges return 0
    /// (never a division by zero or NaN).
    static func normalized(_ value: Double, in range: ClosedRange<Double>) -> Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return clamp((value - range.lowerBound) / span, to: 0...1)
    }

    /// Maps a clamped 0...1 fraction into `range` and applies the step.
    static func value(forFraction fraction: Double, in range: ClosedRange<Double>, step: Double?) -> Double {
        let clamped = clamp(fraction, to: 0...1)
        let raw = range.lowerBound + clamped * (range.upperBound - range.lowerBound)
        return stepped(raw, in: range, step: step)
    }

    /// Accessibility increment/decrement: steps by `step`, or a tenth of the
    /// range when no step is set, clamped to `range`.
    static func adjusted(_ value: Double, direction: Int, in range: ClosedRange<Double>, step: Double?) -> Double {
        let resolvedStep: Double
        if let step, step.isFinite, step > 0 {
            resolvedStep = step
        } else {
            resolvedStep = (range.upperBound - range.lowerBound) / 10.0
        }
        return clamp(value + Double(direction) * resolvedStep, to: range)
    }
}

/// Toybox slider from the foundations/gameplay mockups: an 18pt outlined track
/// whose grape fill runs from the leading edge to the knob center, with a 30pt
/// hard-shadow knob. Total height 44pt (`minTouchTarget`); width is
/// caller-sized with a 44pt minimum.
struct ToyboxSlider: View {
    @Binding private var value: Double
    private let range: ClosedRange<Double>
    private let step: Double?
    private let label: String
    private let valueText: ((Double) -> String)?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    init(
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double? = nil,
        label: String,
        valueText: ((Double) -> String)? = nil
    ) {
        self._value = value
        self.range = range
        self.step = step
        self.label = label
        self.valueText = valueText
    }

    var body: some View {
        GeometryReader { proxy in
            let knobCenter = knobCenterX(width: proxy.size.width)
            ZStack {
                track(knobCenter: knobCenter)
                knob().position(x: knobCenter, y: proxy.size.height / 2)
            }
            .contentShape(Rectangle())
            .gesture(dragGesture(width: proxy.size.width))
        }
        .frame(height: ToyboxMetrics.minTouchTarget)
        .frame(minWidth: ToyboxMetrics.minTouchTarget)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(resolvedValueText)
        .accessibilityAdjustableAction(adjust)
    }

    // MARK: - Geometry

    private func knobCenterX(width: CGFloat) -> CGFloat {
        let fraction = ToyboxSliderMath.normalized(value, in: range)
        return ToyboxMetrics.knobRadius + CGFloat(fraction) * (width - 2 * ToyboxMetrics.knobRadius)
    }

    private func track(knobCenter: CGFloat) -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let shape = RoundedRectangle(cornerRadius: ToyboxMetrics.sliderTrackRadius)
        return shape
            .fill(theme.card)
            .overlay(alignment: .leading) {
                shape.fill(theme.progress).frame(width: max(0, knobCenter))
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(theme.outline, lineWidth: ToyboxMetrics.sliderTrackOutlineWidth)
            }
            .frame(height: ToyboxMetrics.sliderTrackHeight)
    }

    private func knob() -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        return Color.clear
            .frame(width: ToyboxMetrics.knobSide, height: ToyboxMetrics.knobSide)
            .toyboxSlab(
                fill: theme.card,
                outlineColor: theme.outline,
                outlineWidth: ToyboxMetrics.outlineWidth,
                cornerRadius: ToyboxMetrics.knobRadius,
                shadowOffset: ToyboxMetrics.knobShadow
            )
    }

    // MARK: - Interaction

    private func dragGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { gesture in
                guard isEnabled else { return }
                let travel = width - 2 * ToyboxMetrics.knobRadius
                let fraction = ToyboxSliderMath.normalized(
                    gesture.location.x - ToyboxMetrics.knobRadius,
                    in: 0...travel
                )
                value = ToyboxSliderMath.value(forFraction: fraction, in: range, step: step)
            }
    }

    private func adjust(_ direction: AccessibilityAdjustmentDirection) {
        guard isEnabled else { return }
        switch direction {
        case .increment:
            value = ToyboxSliderMath.adjusted(value, direction: 1, in: range, step: step)
        case .decrement:
            value = ToyboxSliderMath.adjusted(value, direction: -1, in: range, step: step)
        @unknown default:
            break
        }
    }

    // MARK: - Accessibility value

    private var resolvedValueText: String {
        if let valueText { return valueText(value) }
        return String(format: value == value.rounded() ? "%.0f" : "%.1f", value)
    }
}
