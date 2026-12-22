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

    /// Ticks that are finite and inside `range`, deduplicated while keeping the given order.
    static func visibleTicks(_ ticks: [Double], in range: ClosedRange<Double>) -> [Double] {
        var seen = Set<Double>()
        return ticks.filter { $0.isFinite && range.contains($0) && seen.insert($0).inserted }
    }

    /// True when `value` lies in the closed interval `(tick - half)...(tick + half)`,
    /// where `half` is half of a finite `step > 0`, else half of a tenth of the
    /// range. An interval test avoids the `abs` boundary miss
    /// (`abs(0.775 - 0.75) == 0.025000000000000022`).
    static func isActiveTick(
        _ tick: Double,
        value: Double,
        in range: ClosedRange<Double>,
        step: Double?
    ) -> Bool {
        let resolvedStep: Double
        if let step, step.isFinite, step > 0 {
            resolvedStep = step
        } else {
            resolvedStep = (range.upperBound - range.lowerBound) / 10.0
        }
        let half = resolvedStep / 2
        let lower = tick - half
        let upper = tick + half
        // Non-finite inputs/widths or a reversed bound make the interval meaningless.
        guard tick.isFinite, value.isFinite, half.isFinite, lower <= upper else { return false }
        return (lower...upper).contains(value)
    }

    /// Horizontal distance the knob center can travel in a width. Layouts can
    /// legally propose less than the 30pt knob width (a horizontal ScrollView
    /// or `.fixedSize()` bypasses the outer minimum); clamping here keeps the
    /// drag range from becoming a reversed `ClosedRange` and trapping.
    static func travel(forWidth width: CGFloat) -> CGFloat {
        max(0, width - 2 * ToyboxMetrics.knobRadius)
    }

    /// Maps a clamped 0...1 fraction into `range` and applies the step.
    /// The exact endpoints bypass snapping: with a non-divisible step
    /// (e.g. `0...8` step `6`) the far edge would otherwise snap back to
    /// the last grid point and the endpoint stays unreachable by dragging.
    static func value(forFraction fraction: Double, in range: ClosedRange<Double>, step: Double?) -> Double {
        let clamped = clamp(fraction, to: 0...1)
        if clamped == 0 { return range.lowerBound }
        if clamped == 1 { return range.upperBound }
        let raw = range.lowerBound + clamped * (range.upperBound - range.lowerBound)
        return stepped(raw, in: range, step: step)
    }

    /// Decimal places needed to write `value` in its shortest round-tripping
    /// form. `String(describing:)` already supplies that shortest decimal,
    /// including scientific notation for tiny steps such as `1e-07`.
    private static func decimalPlaces(in value: Double) -> Int {
        guard value.isFinite else { return 0 }
        var text = String(describing: abs(value))
        var exponent = 0
        if let exponentIndex = text.firstIndex(where: { $0 == "e" || $0 == "E" }) {
            exponent = Int(text[text.index(after: exponentIndex)...]) ?? 0
            text = String(text[..<exponentIndex])
        }
        guard let dotIndex = text.firstIndex(of: ".") else {
            return max(0, -exponent)
        }
        let fraction = text[text.index(after: dotIndex)...]
        let trailingZeros = fraction.reversed().prefix(while: { $0 == "0" }).count
        return max(0, fraction.count - trailingZeros - exponent)
    }

    /// Default spoken value text: enough decimals to distinguish every value
    /// on the lower-bound-anchored step grid. The decimal count comes from the
    /// written precision of the step and both range endpoints (the upper end is
    /// reachable off-grid), so step `0.25` speaks `0.75` as "0.75", and
    /// `0.05...1` with step `0.1` keeps `0.15` and `0.25` distinct. With no
    /// finite positive step, `adjusted` walks a tenth-of-the-range grid, so
    /// precision is endpoint precision + one (e.g. `0...0.1` steps by `0.01`
    /// and must not speak both steps as "0.0"); integers stay bare.
    static func defaultValueText(_ value: Double, step: Double?, in range: ClosedRange<Double>) -> String {
        if value == value.rounded() { return String(format: "%.0f", value) }
        var decimals = max(decimalPlaces(in: range.lowerBound), decimalPlaces(in: range.upperBound))
        if let step, step.isFinite, step > 0 {
            decimals = max(decimals, decimalPlaces(in: step))
        } else {
            decimals += 1
        }
        return String(format: "%.\(max(decimals, 1))f", value)
    }

    /// Keyboard/VoiceOver adjustment: steps on the LOWER-BOUND-ANCHORED grid
    /// (`lowerBound + k * step`), so a non-divisible step still lands on grid
    /// points — in `0...10` with `step: 6` the walk is `0 -> 6 -> 10` and back.
    /// Direction `< 0` lands on the largest grid point strictly below the
    /// clamped value; direction `> 0` the smallest strictly above; results are
    /// clamped so the range ends stay reachable. No finite `step > 0` uses a
    /// tenth of the range, which is itself treated as the grid step.
    static func adjusted(_ value: Double, direction: Int, in range: ClosedRange<Double>, step: Double?) -> Double {
        let clamped = clamp(value, to: range)
        guard direction != 0 else { return clamped }
        let resolvedStep: Double
        if let step, step.isFinite, step > 0 {
            resolvedStep = step
        } else {
            resolvedStep = (range.upperBound - range.lowerBound) / 10.0
        }
        guard resolvedStep.isFinite, resolvedStep > 0, clamped.isFinite else { return clamped }
        let delta = clamped - range.lowerBound
        let rawSteps = delta.isFinite
            ? delta / resolvedStep
            // The subtraction itself overflowed; divide each side first so the
            // count stays finite.
            : (clamped / resolvedStep) - (range.lowerBound / resolvedStep)
        guard rawSteps.isFinite else { return clamped }
        // Fractional steps land rawSteps a rounding hair off an integer
        // (e.g. 24.999999999999996 at 0.25...1.5 step 0.05); normalize those
        // to the integer so ceil/floor can never stall on the same grid point.
        let nearest = rawSteps.rounded()
        let normalized = abs(rawSteps - nearest) <= 1e-9 ? nearest : rawSteps
        let steps: Double
        if direction < 0 {
            steps = max(0, ceil(normalized) - 1)
        } else {
            steps = floor(normalized) + 1
        }
        guard steps.isFinite else { return clamped }
        let snapped = range.lowerBound.addingProduct(steps, resolvedStep)
        guard snapped.isFinite, !snapped.isNaN else { return clamped }
        let result = clamp(snapped, to: range)
        // Increments only: a grid point mathematically at the upper bound can
        // land a rounding hair below it (3 * 0.3 in 0...0.9), leaving clamp
        // short of the bound for one extra, invisibly identical adjustment —
        // snap it exact. On a decrement the tolerance can exceed the whole
        // span (step 1e9 in 0...1) and would snap the lower result back up,
        // pinning the value at the upper bound.
        return direction > 0 && abs(result - range.upperBound) <= 1e-9 * resolvedStep
            ? range.upperBound
            : result
    }
}

/// Pure keyboard mapping for `ToyboxSlider`: left/down decrement, right/up
/// increment. Extracted so the arrow-key contract is unit-testable without a
/// focused view.
enum ToyboxSliderKeyboard {
    static func direction(for key: KeyEquivalent) -> Int? {
        switch key {
        case .leftArrow, .downArrow: return -1
        case .rightArrow, .upArrow: return 1
        default: return nil
        }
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
    private let ticks: [Double]
    private let label: String
    private let valueText: ((Double) -> String)?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    init(
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double? = nil,
        ticks: [Double] = [],
        label: String,
        valueText: ((Double) -> String)? = nil
    ) {
        self._value = value
        self.range = range
        self.step = step
        self.ticks = ticks
        self.label = label
        self.valueText = valueText
    }

    var body: some View {
        GeometryReader { proxy in
            let knobCenter = knobCenterX(for: value, width: proxy.size.width)
            ZStack {
                ForEach(ToyboxSliderMath.visibleTicks(ticks, in: range), id: \.self) { tick in
                    tickCapsule(tick)
                        .position(
                            x: knobCenterX(for: tick, width: proxy.size.width),
                            y: proxy.size.height / 2
                        )
                }
                track(knobCenter: knobCenter)
                knob().position(x: knobCenter, y: proxy.size.height / 2)
            }
            .contentShape(Rectangle())
            .gesture(dragGesture(width: proxy.size.width))
        }
        .frame(height: ToyboxMetrics.minTouchTarget)
        .frame(minWidth: ToyboxMetrics.minTouchTarget)
        .opacity(isEnabled ? 1 : 0.45)
        // Keyboard adjustment: arrow keys route through the same grid math as
        // VoiceOver; disabled sliders neither take focus nor handle keys.
        .focusable(isEnabled)
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow], action: handleKeyPress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(resolvedValueText)
        .accessibilityAdjustableAction(adjust)
    }

    // MARK: - Geometry

    private func knobCenterX(for value: Double, width: CGFloat) -> CGFloat {
        let fraction = ToyboxSliderMath.normalized(value, in: range)
        return ToyboxMetrics.knobRadius + CGFloat(fraction) * ToyboxSliderMath.travel(forWidth: width)
    }

    /// 3 × 34pt tick centred in the 44pt control (y 5–39), drawn behind the track
    /// so a tick lines up with the knob at that value.
    private func tickCapsule(_ tick: Double) -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let isActive = ToyboxSliderMath.isActiveTick(tick, value: value, in: range, step: step)
        return Capsule(style: .circular)
            .fill(isActive ? theme.ink : theme.tick)
            .frame(width: 3, height: 34)
    }

    private func track(knobCenter: CGFloat) -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        // A true capsule: the 9pt radius equals the 18pt track's half height.
        let shape = Capsule(style: .circular)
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

    private func handleKeyPress(_ press: KeyPress) -> KeyPress.Result {
        guard isEnabled, let direction = ToyboxSliderKeyboard.direction(for: press.key) else {
            return .ignored
        }
        value = ToyboxSliderMath.adjusted(value, direction: direction, in: range, step: step)
        return .handled
    }

    private func dragGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { gesture in
                guard isEnabled else { return }
                let travel = ToyboxSliderMath.travel(forWidth: width)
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
        return ToyboxSliderMath.defaultValueText(value, step: step, in: range)
    }
}
