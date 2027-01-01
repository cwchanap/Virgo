// VirgoTests/ToyboxControlsTests.swift
import SwiftUI
import Testing
@testable import Virgo

@Suite("Toybox controls — segmented control, slider, pill toggle")
struct ToyboxControlsTests {
    // MARK: - ToyboxSliderMath (pure unit tests, all platforms)

    @Test("clamp handles bounds, NaN and infinities")
    func clampBasics() {
        let range = 0.0...100.0
        #expect(ToyboxSliderMath.clamp(42, to: range) == 42)
        #expect(ToyboxSliderMath.clamp(-5, to: range) == 0)
        #expect(ToyboxSliderMath.clamp(150, to: range) == 100)
        #expect(ToyboxSliderMath.clamp(Double.nan, to: range) == 0)
        #expect(ToyboxSliderMath.clamp(-Double.infinity, to: range) == 0)
        #expect(ToyboxSliderMath.clamp(Double.infinity, to: range) == 100)
    }

    @Test("stepped snaps to the nearest step anchored at the lower bound")
    func steppedSnapping() {
        // 127 is closest to 125; 140 is closest to 150.
        #expect(ToyboxSliderMath.stepped(127, in: 25.0...150.0, step: 25) == 125)
        #expect(ToyboxSliderMath.stepped(140, in: 25.0...150.0, step: 25) == 150)
        #expect(ToyboxSliderMath.stepped(137, in: 25.0...150.0, step: 5) == 135)
        // Clamp after step on both edges, and before stepping for out-of-range input.
        #expect(ToyboxSliderMath.stepped(300, in: 25.0...150.0, step: 25) == 150)
        #expect(ToyboxSliderMath.stepped(10, in: 25.0...150.0, step: 25) == 25)
        // Midpoint rounding boundary: 12.5/25 rounds away from zero to 1 -> 50.
        #expect(ToyboxSliderMath.stepped(37.5, in: 25.0...150.0, step: 25) == 50)
        // Step product over the upper bound re-clamps (round(10/6) * 6 == 12 > 10).
        #expect(ToyboxSliderMath.stepped(10, in: 0.0...10.0, step: 6) == 10)
        // Step product overflowing to +infinity clamps onto the upper bound
        // (2 * 1e308 exceeds max Double; the upper bound is 1.7e308).
        #expect(ToyboxSliderMath.stepped(1.6e308, in: 0.0...1.7e308, step: 1e308) == 1.7e308)
        // Overflow-safe path: delta is finite (1.7e308), steps round to 2, and
        // FMA resolves 2 * 1e308 + (-1e308) to 1e308 with no intermediate
        // overflow — the pre-FMA code wrongly clamped this to 1.5e308.
        #expect(ToyboxSliderMath.stepped(7e307, in: -1e308...1.5e308, step: 1e308) == 1e308)
        // Delta itself overflows (1e308 - (-1e308) == 2e308 > maxDouble); the
        // divide-each-side fallback yields steps == 2 -> 1e308 via FMA.
        #expect(ToyboxSliderMath.stepped(1e308, in: -1e308...1.5e308, step: 1e308) == 1e308)
        // Denormal-tiny step: 50/1e-309 overflows to +infinity; keep the clamped value.
        #expect(ToyboxSliderMath.stepped(50, in: 0.0...100.0, step: 1e-309) == 50)
        // step nil / 0 / negative / NaN passes the clamped value through.
        #expect(ToyboxSliderMath.stepped(63.7, in: 25.0...150.0, step: nil) == 63.7)
        #expect(ToyboxSliderMath.stepped(63.7, in: 25.0...150.0, step: 0) == 63.7)
        #expect(ToyboxSliderMath.stepped(63.7, in: 25.0...150.0, step: -5) == 63.7)
        #expect(ToyboxSliderMath.stepped(63.7, in: 25.0...150.0, step: .infinity) == 63.7)
        #expect(ToyboxSliderMath.stepped(Double.nan, in: 25.0...150.0, step: 25) == 25)
    }

    @Test("normalized maps bounds and clamps; degenerate range yields 0")
    func normalizedBasics() {
        #expect(ToyboxSliderMath.normalized(0, in: 0.0...100.0) == 0)
        #expect(ToyboxSliderMath.normalized(50, in: 0.0...100.0) == 0.5)
        #expect(ToyboxSliderMath.normalized(100, in: 0.0...100.0) == 1)
        #expect(ToyboxSliderMath.normalized(-20, in: 0.0...100.0) == 0)
        #expect(ToyboxSliderMath.normalized(120, in: 0.0...100.0) == 1)
        #expect(ToyboxSliderMath.normalized(40, in: 20.0...60.0) == 0.5)
        // Degenerate 5...5 must return 0, never NaN.
        #expect(ToyboxSliderMath.normalized(5, in: 5.0...5.0) == 0)
    }

    @Test("visibleTicks drops NaN, infinities, out-of-range and duplicate ticks")
    func visibleTicksFiltersNonFiniteOutOfRangeAndDuplicates() {
        let range = 0.25...1.5
        let ticks = [
            0.5, Double.nan, 0.75, Double.infinity, -Double.infinity,
            0.2, 1.0, 0.75, 1.5, 1.6, 1.25, 1.0
        ]
        #expect(ToyboxSliderMath.visibleTicks(ticks, in: range) == [0.5, 0.75, 1.0, 1.5, 1.25])
    }

    @Test("isActiveTick treats the step half-width as a closed interval")
    func activeTickClosedInterval() {
        let range = 0.25...1.5
        #expect(ToyboxSliderMath.isActiveTick(0.75, value: 0.725, in: range, step: 0.05))
        #expect(ToyboxSliderMath.isActiveTick(0.75, value: 0.775, in: range, step: 0.05))
        #expect(!ToyboxSliderMath.isActiveTick(0.75, value: 0.72, in: range, step: 0.05))
        #expect(!ToyboxSliderMath.isActiveTick(0.75, value: 0.78, in: range, step: 0.05))
    }

    @Test("isActiveTick with no positive finite step uses a tenth of the range")
    func activeTickFallbackStep() {
        let range = 0.0...1.0
        // The fallback step is 0.1, so half is 0.05 around the 0.5 tick.
        #expect(ToyboxSliderMath.isActiveTick(0.5, value: 0.46, in: range, step: nil))
        #expect(ToyboxSliderMath.isActiveTick(0.5, value: 0.54, in: range, step: nil))
        #expect(!ToyboxSliderMath.isActiveTick(0.5, value: 0.44, in: range, step: nil))
        #expect(!ToyboxSliderMath.isActiveTick(0.5, value: 0.56, in: range, step: nil))
        // A finer explicit step narrows the half-width; nil, zero and non-finite steps keep the fallback.
        #expect(!ToyboxSliderMath.isActiveTick(0.5, value: 0.52, in: range, step: 0.01))
        #expect(ToyboxSliderMath.isActiveTick(0.5, value: 0.52, in: range, step: 0.0))
        #expect(ToyboxSliderMath.isActiveTick(0.5, value: 0.52, in: range, step: .nan))
        #expect(ToyboxSliderMath.isActiveTick(0.5, value: 0.52, in: range, step: .infinity))
    }

    @Test("isActiveTick rejects non-finite inputs and overflowed fallback widths")
    func activeTickRejectsNonFiniteInputsAndOverflowedFallback() {
        let range = 0.0...1.0
        #expect(!ToyboxSliderMath.isActiveTick(.nan, value: 0.5, in: range, step: 0.1))
        #expect(!ToyboxSliderMath.isActiveTick(.infinity, value: 0.5, in: range, step: 0.1))
        #expect(!ToyboxSliderMath.isActiveTick(0.5, value: .nan, in: range, step: 0.1))
        #expect(!ToyboxSliderMath.isActiveTick(0.5, value: .infinity, in: range, step: 0.1))

        // The implicit tenth-of-range width overflows on this huge finite span;
        // without the finite-width guard every finite value would read as active.
        let hugeRange = (-Double.greatestFiniteMagnitude)...Double.greatestFiniteMagnitude
        #expect(!ToyboxSliderMath.isActiveTick(0, value: 0, in: hugeRange, step: nil))
    }

    @Test("value(forFraction:) maps fractions through the range and step")
    func fractionMapping() {
        #expect(ToyboxSliderMath.value(forFraction: 0, in: 0.0...100.0, step: nil) == 0)
        #expect(ToyboxSliderMath.value(forFraction: 0.5, in: 0.0...100.0, step: nil) == 50)
        #expect(ToyboxSliderMath.value(forFraction: 1, in: 0.0...100.0, step: nil) == 100)
        // Fractions outside 0...1 clamp first.
        #expect(ToyboxSliderMath.value(forFraction: -0.5, in: 0.0...100.0, step: nil) == 0)
        #expect(ToyboxSliderMath.value(forFraction: 1.5, in: 0.0...100.0, step: nil) == 100)
        #expect(ToyboxSliderMath.value(forFraction: 0.5, in: 25.0...75.0, step: nil) == 50)
        // 0.6 of 0...100 = 60, snapped to the nearest 25-step = 50.
        #expect(ToyboxSliderMath.value(forFraction: 0.6, in: 0.0...100.0, step: 25) == 50)
        // Exact endpoints bypass snapping: 0...8 step 6 must still reach 8
        // by dragging to the far edge (interior fractions keep snapping).
        #expect(ToyboxSliderMath.value(forFraction: 1, in: 0.0...8.0, step: 6) == 8)
        #expect(ToyboxSliderMath.value(forFraction: 0, in: 0.0...8.0, step: 6) == 0)
        #expect(ToyboxSliderMath.value(forFraction: 0.99, in: 0.0...8.0, step: 6) == 6)
    }

    @Test("defaultValueText distinguishes every value on the step grid")
    func defaultValueTextPrecision() {
        // Step 0.05 needs two decimals: 0.30 and 0.35 must not both read 0.3.
        #expect(ToyboxSliderMath.defaultValueText(0.30, step: 0.05, in: 0...1) == "0.30")
        #expect(ToyboxSliderMath.defaultValueText(0.35, step: 0.05, in: 0...1) == "0.35")
        #expect(ToyboxSliderMath.defaultValueText(0.25, step: 0.05, in: 0...1) == "0.25")
        // Step 0.25 needs its own two decimals: 0.75 must not read 0.8.
        #expect(ToyboxSliderMath.defaultValueText(0.75, step: 0.25, in: 0...1) == "0.75")
        // The lower endpoint anchors the grid: 0.15 and 0.25 must not both read 0.2.
        #expect(ToyboxSliderMath.defaultValueText(0.15, step: 0.1, in: 0.05...1) == "0.15")
        #expect(ToyboxSliderMath.defaultValueText(0.25, step: 0.1, in: 0.05...1) == "0.25")
        // The exact upper endpoint is reachable off-grid and keeps its own precision.
        #expect(ToyboxSliderMath.defaultValueText(0.05, step: 0.1, in: 0...0.05) == "0.05")
        // Scientific-notation steps still contribute their decimal precision.
        #expect(ToyboxSliderMath.defaultValueText(0.0000001, step: 1e-7, in: 0...1) == "0.0000001")
        // No step keeps the historical one-decimal/integer shapes.
        #expect(ToyboxSliderMath.defaultValueText(0.35, step: nil, in: 0...1) == "0.3")
        #expect(ToyboxSliderMath.defaultValueText(0.35, step: 0, in: 0...1) == "0.3")
        // No-step adjustments walk a tenth-of-the-range grid (`adjusted`):
        // in 0...0.1 that grid is 0.01, so successive values must not both
        // speak as "0.0" — precision derives from the implicit grid.
        let firstStep = ToyboxSliderMath.adjusted(0, direction: 1, in: 0...0.1, step: nil)
        let secondStep = ToyboxSliderMath.adjusted(firstStep, direction: 1, in: 0...0.1, step: nil)
        #expect(ToyboxSliderMath.defaultValueText(firstStep, step: nil, in: 0...0.1) == "0.01")
        #expect(ToyboxSliderMath.defaultValueText(secondStep, step: nil, in: 0...0.1) == "0.02")
        #expect(ToyboxSliderMath.defaultValueText(8, step: 6, in: 0...8) == "8")
        #expect(ToyboxSliderMath.defaultValueText(8, step: nil, in: 0...8) == "8")
    }

    @Test("slider travel clamps to zero below the knob width")
    func travelNeverReverses() {
        #expect(ToyboxSliderMath.travel(forWidth: 0) == 0)
        #expect(ToyboxSliderMath.travel(forWidth: 20) == 0)
        #expect(ToyboxSliderMath.travel(forWidth: ToyboxMetrics.knobSide) == 0)
        #expect(ToyboxSliderMath.travel(forWidth: ToyboxMetrics.minTouchTarget) == 14)
    }

    @Test("adjusted increments and decrements with clamping at bounds")
    func adjustedStepping() {
        // No step: a tenth of the range per adjustment.
        #expect(ToyboxSliderMath.adjusted(0, direction: 1, in: 0.0...100.0, step: nil) == 10)
        #expect(ToyboxSliderMath.adjusted(100, direction: -1, in: 0.0...100.0, step: nil) == 90)
        #expect(ToyboxSliderMath.adjusted(0, direction: -1, in: 0.0...100.0, step: nil) == 0)
        #expect(ToyboxSliderMath.adjusted(100, direction: 1, in: 0.0...100.0, step: nil) == 100)
        // With a step.
        #expect(ToyboxSliderMath.adjusted(50, direction: 1, in: 0.0...100.0, step: 25) == 75)
        #expect(ToyboxSliderMath.adjusted(50, direction: -1, in: 0.0...100.0, step: 25) == 25)
        #expect(ToyboxSliderMath.adjusted(90, direction: 1, in: 0.0...100.0, step: 25) == 100)
    }

    @Test("adjusted walks the lower-bound-anchored grid for non-divisible steps")
    func adjustedGridStepping() {
        // 0...10 with step 6: grid points [0, 6, 10] — the full walk never
        // leaves the grid (the old value + step arithmetic landed on 4).
        #expect(ToyboxSliderMath.adjusted(0, direction: 1, in: 0.0...10.0, step: 6) == 6)
        #expect(ToyboxSliderMath.adjusted(6, direction: 1, in: 0.0...10.0, step: 6) == 10)
        #expect(ToyboxSliderMath.adjusted(10, direction: 1, in: 0.0...10.0, step: 6) == 10)
        #expect(ToyboxSliderMath.adjusted(10, direction: -1, in: 0.0...10.0, step: 6) == 6)
        #expect(ToyboxSliderMath.adjusted(6, direction: -1, in: 0.0...10.0, step: 6) == 0)
        #expect(ToyboxSliderMath.adjusted(0, direction: -1, in: 0.0...10.0, step: 6) == 0)
        // Off-grid values land on the next grid point strictly beyond them.
        #expect(ToyboxSliderMath.adjusted(8, direction: -1, in: 0.0...10.0, step: 6) == 6)
        #expect(ToyboxSliderMath.adjusted(8, direction: 1, in: 0.0...10.0, step: 6) == 10)
        // Direction 0 mutates nothing.
        #expect(ToyboxSliderMath.adjusted(4, direction: 0, in: 0.0...10.0, step: 6) == 4)
    }

    /// Full round-trip walks: strict progress on every press and an exact
    /// landing on both bounds. Fractional steps (`0.05`, `0.1`) and the
    /// default tenth-of-range grid (`nil`) all stall under a one-ulp
    /// `rawSteps` drift without the nearest-integer normalization.
    @Test("adjusted round-trip walks never stall and land exactly on the bounds")
    func adjustedRoundTripWalks() {
        func walk(
            _ range: ClosedRange<Double>,
            step: Double?,
            direction: Int,
            expectedEnd: Double,
            expectedSteps: Int
        ) {
            var value = direction > 0 ? range.lowerBound : range.upperBound
            var previous = value
            for stepIndex in 0..<expectedSteps {
                value = ToyboxSliderMath.adjusted(value, direction: direction, in: range, step: step)
                #expect(
                    direction > 0 ? value > previous : value < previous,
                    "walk stalled at \(previous) on step \(stepIndex) (got \(value))"
                )
                previous = value
            }
            #expect(value == expectedEnd, "walk ended at \(value), expected \(expectedEnd)")
            #expect(
                ToyboxSliderMath.adjusted(value, direction: direction, in: range, step: step) == value,
                "walking past \(expectedEnd) must stay pinned"
            )
        }

        // 0.25...1.5 step 0.05: exactly 25 grid points each way.
        walk(0.25...1.5, step: 0.05, direction: 1, expectedEnd: 1.5, expectedSteps: 25)
        walk(0.25...1.5, step: 0.05, direction: -1, expectedEnd: 0.25, expectedSteps: 25)
        // 0...1 step 0.1: exactly 10 grid points each way.
        walk(0.0...1.0, step: 0.1, direction: 1, expectedEnd: 1.0, expectedSteps: 10)
        walk(0.0...1.0, step: 0.1, direction: -1, expectedEnd: 0.0, expectedSteps: 10)
        // Default grid (step nil) is a tenth of the range: also 10 each way.
        walk(0.0...1.0, step: nil, direction: 1, expectedEnd: 1.0, expectedSteps: 10)
        walk(0.0...1.0, step: nil, direction: -1, expectedEnd: 0.0, expectedSteps: 10)
        // Grid points mathematically at the upper bound must land on it
        // exactly: 3 * 0.3 and 10 * 0.09 both round a hair below 0.9, which
        // spoken text already reports as "0.9" — one extra increment would
        // otherwise be needed to reach the bound.
        walk(0.0...0.9, step: 0.3, direction: 1, expectedEnd: 0.9, expectedSteps: 3)
        walk(0.0...0.9, step: nil, direction: 1, expectedEnd: 0.9, expectedSteps: 10)
        // The upper-bound snap is increments-only: with a step wider than the
        // span its tolerance covers the whole range, and snapping a decrement
        // would pin the value at the upper bound (1 -> 0 snapped back to 1).
        walk(0.0...1.0, step: 1e9, direction: -1, expectedEnd: 0.0, expectedSteps: 1)
        walk(0.0...1.0, step: 1e9, direction: 1, expectedEnd: 1.0, expectedSteps: 1)
    }

    @Test("keyboard mapping: left/down decrement, right/up increment, others ignored")
    func keyboardDirectionMapping() {
        #expect(ToyboxSliderKeyboard.direction(for: .leftArrow) == -1)
        #expect(ToyboxSliderKeyboard.direction(for: .downArrow) == -1)
        #expect(ToyboxSliderKeyboard.direction(for: .rightArrow) == 1)
        #expect(ToyboxSliderKeyboard.direction(for: .upArrow) == 1)
        #expect(ToyboxSliderKeyboard.direction(for: .space) == nil)
        #expect(ToyboxSliderKeyboard.direction(for: .delete) == nil)
    }

#if os(macOS)
    // MARK: - Hosted renders (RenderRasterProbe is AppKit-backed)

    private static let controlCanvasSize = CGSize(width: 320, height: 80)

    @MainActor
    @Test("slider renders distinct bitmaps at min, mid and max — fill and knob move")
    func sliderBitmapsMoveWithValue() throws {
        func canvas(value: Double) -> some View {
            ToyboxSlider(value: .constant(value), range: 0...100, label: "Example slider")
                .frame(width: 240)
                .frame(width: Self.controlCanvasSize.width, height: Self.controlCanvasSize.height)
                .background(Color(hex: 0xFFFFFF))
        }
        let min = try rasterizeHostedView(canvas(value: 0), size: Self.controlCanvasSize, colorScheme: .light)
        let mid = try rasterizeHostedView(canvas(value: 50), size: Self.controlCanvasSize, colorScheme: .light)
        let max = try rasterizeHostedView(canvas(value: 100), size: Self.controlCanvasSize, colorScheme: .light)

        #expect(differingPixelFraction(min, mid) > 0.005, "slider mid render must differ from min")
        #expect(differingPixelFraction(mid, max) > 0.005, "slider max render must differ from mid")
        #expect(differingPixelFraction(min, max) > 0.005, "slider max render must differ from min")

        // Grape (#B79CFF) progress pixels grow monotonically with the value.
        let minGrape = min.count(where: Self.isProgressFill)
        let midGrape = mid.count(where: Self.isProgressFill)
        let maxGrape = max.count(where: Self.isProgressFill)
        #expect(minGrape < midGrape, "grape fill must grow from min (\(minGrape)) to mid (\(midGrape))")
        #expect(midGrape < maxGrape, "grape fill must grow from mid (\(midGrape)) to max (\(maxGrape))")
    }

    @MainActor
    @Test("ticked slider paints the active tick ink and other ticks in tick colour")
    func sliderTicksPaintActiveAndInactiveColours() throws {
        let range = 0.25...1.5
        let size = CGSize(width: 230, height: 44)
        let travel = ToyboxSliderMath.travel(forWidth: size.width)
        func tickColumn(_ tick: Double) -> Int {
            let fraction = ToyboxSliderMath.normalized(tick, in: range)
            return Int((ToyboxMetrics.knobRadius + CGFloat(fraction) * travel).rounded())
        }
        func canvas(scheme: ColorScheme) -> some View {
            ToyboxSlider(
                value: .constant(1.0),
                range: range,
                step: 0.05,
                ticks: [0.5, 0.75, 1.0, 1.25],
                label: "Ticked slider"
            )
            .frame(width: size.width, height: size.height)
            .toyboxSurface()
            .environment(\.colorScheme, scheme)
        }

        let modes: [(ColorScheme, ToyboxThemeHex)] = [(.light, .light), (.dark, .dark)]
        for (scheme, hex) in modes {
            // Scale-1 ImageRenderer: the hosted 2× snapshot downscales the 3pt tick
            // with ringing beyond the ±2 per-channel tolerance at its centre column.
            let bitmap = try rasterizeView(canvas(scheme: scheme), size: size)
            // Row 6 is inside the tick tip (5–7pt), above the knob top (7pt) and
            // track (13pt); the capsule fully covers the exact knob-centre column
            // there, so the expected pixel is the role colour.
            let activeColumn = tickColumn(1.0)
            Self.assertPixel(
                visualPixel(bitmap, x: activeColumn, y: 6),
                hex: hex.ink,
                label: "\(scheme) active tick at centre column \(activeColumn)"
            )
            let inactiveColumn = tickColumn(0.5)
            Self.assertPixel(
                visualPixel(bitmap, x: inactiveColumn, y: 6),
                hex: hex.tick,
                label: "\(scheme) inactive tick at centre column \(inactiveColumn)"
            )
        }
    }

    @MainActor
    @Test("toggle renders distinct bitmaps for off, on and disabled")
    func toggleBitmapsDifferByState() throws {
        func canvas(isOn: Bool, disabled: Bool) -> some View {
            ToyboxToggle(
                onLabel: "Click on",
                offLabel: "Click off",
                systemImage: "metronome",
                isOn: .constant(isOn)
            )
            .disabled(disabled)
            .frame(width: Self.controlCanvasSize.width, height: Self.controlCanvasSize.height)
            .background(Color(hex: 0xFFFFFF))
        }
        let off = try rasterizeHostedView(
            canvas(isOn: false, disabled: false),
            size: Self.controlCanvasSize,
            colorScheme: .light
        )
        let on = try rasterizeHostedView(
            canvas(isOn: true, disabled: false),
            size: Self.controlCanvasSize,
            colorScheme: .light
        )
        let disabled = try rasterizeHostedView(
            canvas(isOn: false, disabled: true),
            size: Self.controlCanvasSize,
            colorScheme: .light
        )

        #expect(differingPixelFraction(off, on) > 0.005, "toggle on render must differ from off")
        #expect(differingPixelFraction(off, disabled) > 0.005, "disabled toggle render must differ from off")
        #expect(differingPixelFraction(on, disabled) > 0.005, "disabled toggle render must differ from on")
    }

    /// Asserts a pixel matches `hex` within ±2 per channel.
    private static func assertPixel(_ pixel: RasterPixel, hex: UInt32, label: String) {
        let expected = rasterPixel(hex: hex)
        let redDelta = abs(Int(pixel.red) - Int(expected.red))
        let greenDelta = abs(Int(pixel.green) - Int(expected.green))
        let blueDelta = abs(Int(pixel.blue) - Int(expected.blue))
        #expect(
            redDelta <= 2 && greenDelta <= 2 && blueDelta <= 2,
            "\(label): got rgb(\(pixel.red), \(pixel.green), \(pixel.blue)), expected #\(String(hex, radix: 16))"
        )
    }

    /// Grape progress fill (#B79CFF) with rasterization tolerance.
    private static func isProgressFill(_ pixel: RasterPixel) -> Bool {
        abs(Int(pixel.red) - 0xB7) <= 40
            && abs(Int(pixel.green) - 0x9C) <= 40
            && abs(Int(pixel.blue) - 0xFF) <= 40
    }

#if DEBUG
    // MARK: - Controls gallery (references the DEBUG-only gallery section)

    private static let gallerySize = CGSize(width: 1280, height: 900)

    @MainActor
    @Test("controls gallery renders light and dark and writes labeled PNGs")
    func controlsGalleryRendersLightAndDarkWithPNGArtifacts() throws {
        let directory = Self.artifactDirectory()
        let lightURL = directory.appendingPathComponent("controls-light.png")
        let darkURL = directory.appendingPathComponent("controls-dark.png")

        // The outer 20pt padding gives the slab hard shadows clearance on all
        // four sides; the infinite frame + `.toyboxSurface()` paints ground over
        // every pixel — otherwise the centered section leaves transparent bands
        // and the edge-clipping check would compare transparent to transparent.
        let light = try rasterizeHostedView(
            ToyboxControlsGallerySection()
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toyboxSurface(),
            size: Self.gallerySize,
            colorScheme: .light,
            outputURL: lightURL
        )
        let dark = try rasterizeHostedView(
            ToyboxControlsGallerySection()
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toyboxSurface(),
            size: Self.gallerySize,
            colorScheme: .dark,
            outputURL: darkURL
        )

        // Nothing clips: all four 1px border edges (top/bottom rows, left/right
        // columns) are pure resolved ground in BOTH schemes when content fits.
        for (bitmap, label) in [(light, "light"), (dark, "dark")] {
            let groundPixel = bitmap.pixel(at: 0)
            #expect(
                borderPixels(of: bitmap).allSatisfy { channelDelta($0, groundPixel) <= 12 },
                "\(label) controls gallery content clipped at a canvas edge"
            )
        }

        let minimumInk = Int(Self.gallerySize.width * Self.gallerySize.height / 50)
        for (bitmap, label) in [(light, "light"), (dark, "dark")] {
            let background = bitmap.pixel(at: 0)
            let ink = bitmap.count { channelDelta($0, background) > 12 }
            #expect(ink > minimumInk, "\(label) render has no ink")
        }
        #expect(differingPixelFraction(light, dark) > 0.05, "controls gallery light and dark renders must differ")

        for url in [lightURL, darkURL] {
            let data = try #require(try? Data(contentsOf: url), "missing PNG at \(url.path)")
            #expect(data.count > 8, "PNG at \(url.path) is empty")
        }
    }

    /// Honors `TOYBOX_ARTIFACT_DIR` (xcodebuild forwards `TEST_RUNNER_`-prefixed
    /// env vars stripped of the prefix); falls back to a clean temp directory.
    private static func artifactDirectory() -> URL {
        if let custom = ProcessInfo.processInfo.environment["TOYBOX_ARTIFACT_DIR"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("toybox-artifacts", isDirectory: true)
    }
#endif // DEBUG

    // MARK: - Hosted accessibility

    @MainActor
    @Test("pill toggle exposes native toggle role, 0/1 value; press flips only when enabled")
    func toggleActionFlipsBindingOnlyWhenEnabled() throws {
        final class StateBox {
            var isOn = false
        }
        let box = StateBox()
        let viewport = CGSize(width: 320, height: 80)
        func canvas(disabled: Bool, isOn: Bool) -> some View {
            ToyboxToggle(
                onLabel: "Click on",
                offLabel: "Click off",
                systemImage: "metronome",
                isOn: Binding(get: { isOn }, set: { box.isOn = $0 })
            )
            .disabled(disabled)
            .frame(width: viewport.width, height: viewport.height)
        }

        // The accessibility face is a native toggle: checkbox/switch role and
        // a 0/1 value readback — never a plain button with manual traits.
        for (isOn, expectedValue, label) in [(false, "0", "Click off"), (true, "1", "Click on")] {
            let info = hostedAccessibilityNode(
                of: canvas(disabled: false, isOn: isOn),
                viewport: viewport,
                targetLabel: label
            )
            let node = try #require(info, "no accessibility element labeled \"\(label)\"")
            #expect(
                node.role == "AXCheckBox" || node.role == "AXSwitch",
                "toggle must expose a native toggle role; got \(node.role ?? "nil")"
            )
            #expect(node.value == expectedValue, "toggle value must read \(expectedValue); got \(node.value ?? "nil")")
        }

        // Enabled: activation dispatches the toggle action and flips the binding.
        box.isOn = false
        let enabled = hostedPerformPress(
            of: canvas(disabled: false, isOn: box.isOn),
            viewport: viewport,
            targetLabel: "Click off"
        )
        #expect(enabled.found, "no pressable accessibility element labeled “Click off”")
        #expect(box.isOn, "activating the enabled toggle must flip isOn")

        // Disabled: still present in the tree, but the press stays inert.
        box.isOn = false
        let disabled = hostedPerformPress(
            of: canvas(disabled: true, isOn: box.isOn),
            viewport: viewport,
            targetLabel: "Click off"
        )
        #expect(disabled.found, "disabled toggle must remain in the accessibility tree")
        #expect(!box.isOn, "activating a disabled toggle must not flip isOn")
    }

    @MainActor
    @Test("a segment's dot shows its colour; segments without one have none")
    func segmentDots() throws {
        let size = CGSize(width: 240, height: 90)
        let mintPixels = try [ToyboxCandy.mint.color, nil].map { dot in
            try rasterizeHostedView(
                ToyboxSegmentedControl(
                    selection: .constant(1),
                    options: [ToyboxSegmentOption(value: 1, label: "Easy", dot: dot)]
                ),
                size: size
            )
            .count { channelDelta($0, RasterPixel(red: 0x35, green: 0xD6, blue: 0xAE, alpha: 255)) <= 24 }
        }
        #expect(mintPixels[0] > 60)
        #expect(mintPixels[1] == 0)
    }

    @MainActor
    @Test("hosted accessibility tree exposes segment, slider and toggle labels")
    func hostedAccessibilityExposesControlLabels() {
        let viewport = CGSize(width: 640, height: 460)
        let canvas = VStack(alignment: .leading, spacing: 16) {
            ToyboxSegmentedControl(
                selection: .constant("Downloaded"),
                options: [
                    ToyboxSegmentOption(value: "Downloaded", label: "Downloaded"),
                    ToyboxSegmentOption(value: "Server", label: "Server")
                ],
                accessibilityLabel: "Chart source"
            )
            ToyboxSlider(value: .constant(60), range: 0...100, label: "Example slider")
            ToyboxToggle(onLabel: "Click on", offLabel: "Click off", systemImage: "metronome", isOn: .constant(true))
            ToyboxToggle(onLabel: "Click on", offLabel: "Click off", systemImage: "metronome", isOn: .constant(false))
        }
        .padding(24)
        .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)
        .toyboxSurface()

        let dump = hostedAccessibilityLabels(of: canvas, viewport: viewport)
        for label in ["Downloaded", "Server", "Example slider", "Click on", "Click off"] {
            #expect(
                dump.labels.contains(label),
                "missing accessibility label “\(label)”; tree exposed: \(dump.nodeKinds)"
            )
        }
    }
#endif // os(macOS)
}

#if os(macOS)
// MARK: - Pixel comparison helpers (file-private; shared shape with ToyboxActionsTests)

private func channelDelta(_ a: RasterPixel, _ b: RasterPixel) -> Int {
    abs(Int(a.red) - Int(b.red))
        + abs(Int(a.green) - Int(b.green))
        + abs(Int(a.blue) - Int(b.blue))
}

/// The four 1px canvas border edges: top and bottom rows, left and right columns.
private func borderPixels(of bitmap: RasterBitmap) -> [RasterPixel] {
    var pixels: [RasterPixel] = []
    let lastRowIndex = (bitmap.height - 1) * bitmap.width
    for x in 0..<bitmap.width {
        pixels.append(bitmap.pixel(at: x))
        pixels.append(bitmap.pixel(at: lastRowIndex + x))
    }
    for y in 0..<bitmap.height {
        pixels.append(bitmap.pixel(at: y * bitmap.width))
        pixels.append(bitmap.pixel(at: y * bitmap.width + bitmap.width - 1))
    }
    return pixels
}

private func differingPixelFraction(_ a: RasterBitmap, _ b: RasterBitmap) -> Double {
    guard a.pixelCount == b.pixelCount, a.pixelCount > 0 else { return 1 }
    let differing = (0..<a.pixelCount).filter { channelDelta(a.pixel(at: $0), b.pixel(at: $0)) > 24 }.count
    return Double(differing) / Double(a.pixelCount)
}
#endif
