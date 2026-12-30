// VirgoTests/ToyboxActionsTests.swift
import SwiftUI
import Testing
@testable import Virgo

@Suite("Toybox actions — slab card and buttons")
struct ToyboxActionsTests {
    // MARK: - Touch target enforcement (all platforms)

    @Test("round icon diameter clamps to the 44pt touch target")
    func roundIconTouchTarget() {
        #expect(ToyboxRoundIconButtonStyle(diameter: 20).resolvedDiameter >= ToyboxMetrics.minTouchTarget)
    }

    @Test("outline button height clamps to the 44pt touch target")
    func outlineTouchTarget() {
        #expect(ToyboxOutlineButtonStyle(minHeight: 20).resolvedMinHeight >= ToyboxMetrics.minTouchTarget)
    }

    @Test("ink pill defaults match today's pill; custom height/shadow override and clamp")
    func inkPillGeometryDefaultsAndOverrides() {
        // Default-vs-hero: untouched defaults render the existing 48pt/4pt pill.
        #expect(ToyboxInkPillButtonStyle().resolvedMinHeight == ToyboxMetrics.pillHeight)
        #expect(ToyboxInkPillButtonStyle().shadowOffset == ToyboxMetrics.smallShadow)
        #expect(ToyboxInkPillButtonStyle(minHeight: 20).resolvedMinHeight >= ToyboxMetrics.minTouchTarget)
        // Start hero pill overrides.
        let hero = ToyboxInkPillButtonStyle(
            minWidth: 300,
            minHeight: 84,
            shadowOffset: ToyboxMetrics.confirmShadow
        )
        #expect(hero.resolvedMinHeight == 84)
        #expect(hero.shadowOffset == ToyboxMetrics.confirmShadow)
    }

#if os(macOS)
    // MARK: - Hosted press/disabled matrix (RenderRasterProbe is AppKit-backed)

    /// Fixed canvas per variant: the button, the mint marker and the sky
    /// marker are siblings in a real top-anchored flow, so both markers'
    /// laid-out positions depend on the button's measured size — a width
    /// change moves the mint marker, a height change moves the sky marker.
    private static let pressCanvasSize = CGSize(width: 320, height: 88)
    private static let markerSide: CGFloat = 16

    @MainActor
    @Test("pill/outline/destructive buttons keep a 44pt minimum width for tiny labels")
    func buttonsEnforceMinimumTouchWidth() {
        for button in [
            AnyView(ToyboxInkPillButton("") {}),
            AnyView(ToyboxOutlineButton("") {}),
            AnyView(ToyboxDestructiveButton("", systemImage: nil) {})
        ] {
            let host = NSHostingView(rootView: button)
            host.layoutSubtreeIfNeeded()
            #expect(
                host.fittingSize.width >= ToyboxMetrics.minTouchTarget,
                "tiny-label button laid out at \(host.fittingSize.width)pt — under the 44pt touch width"
            )
        }
    }

    @MainActor
    @Test("round icon and ink pill silhouettes leave corner regions strictly ground")
    func circularSilhouettesHaveNoCornerTabs() throws {
        // 48×48 round icon centered at (40, 40) on an 80×80 ground canvas:
        // radius 24, so the square-corner probes sit ~31pt from the center —
        // far outside the circular slab + outline. Any strokeBorder tab on a
        // `.continuous` squircle would paint ink exactly there.
        let round = try rasterizeHostedView(
            ToyboxRoundIconButton(systemImage: "arrow.counterclockwise", accessibilityLabel: "Restart") {}
                .frame(width: 80, height: 80)
                .toyboxSurface(),
            size: CGSize(width: 80, height: 80),
            colorScheme: .light
        )
        let roundGround = round.pixel(at: 0)
        for point in [(18, 18), (61, 18), (18, 61), (61, 61)] {
            #expect(
                channelDelta(round.pixel(at: point.1 * round.width + point.0), roundGround) <= 6,
                "round icon outline tab protrusion in the corner region at \(point)"
            )
        }

        // 120×48 ink pill slab — `minWidth` makes the painted SLAB itself
        // 120pt wide — centered on a clean ground canvas: (16, 16)–(136, 64),
        // capsule end-cap centers (40, 40)/(112, 40), radius 24. Corner
        // probes sit outside the circular end-caps, where tab protrusions
        // would land; interior probes sit inside both caps, proving the
        // probe rasterizes the real pill slab instead of empty canvas.
        let pill = try rasterizeHostedView(
            ToyboxInkPillButton("Play", minWidth: 120) {}
                .frame(width: 152, height: 80)
                .toyboxSurface(),
            size: CGSize(width: 152, height: 80),
            colorScheme: .light
        )
        let pillGround = pill.pixel(at: 0)
        for point in [(18, 18), (134, 18), (18, 61), (134, 61)] {
            #expect(
                channelDelta(pill.pixel(at: point.1 * pill.width + point.0), pillGround) <= 6,
                "ink pill outline tab protrusion in the capsule corner at \(point)"
            )
        }
        for point in [(28, 40), (128, 40)] {
            #expect(
                channelDelta(pill.pixel(at: point.1 * pill.width + point.0), pillGround) > 24,
                "ink pill end-cap interior at \(point) must be pill ink, not ground"
            )
        }
    }

    @MainActor
    @Test("press and disabled states differ from resting without sibling reflow")
    func buttonStatesDifferWithoutSiblingReflow() throws {
        try assertPressBehavior("ink pill") { press, disabled in
            AnyView(
                ToyboxInkPillButton("Play", systemImage: "play.fill", previewPressed: press) {}
                    .disabled(disabled)
            )
        }
        try assertPressBehavior("outline") { press, disabled in
            AnyView(
                ToyboxOutlineButton("Retry", systemImage: "arrow.clockwise", previewPressed: press) {}
                    .disabled(disabled)
            )
        }
        try assertPressBehavior("round icon") { press, disabled in
            AnyView(
                ToyboxRoundIconButton(
                    systemImage: "arrow.counterclockwise",
                    accessibilityLabel: "Restart",
                    previewPressed: press
                ) {}
                .disabled(disabled)
            )
        }
        try assertPressBehavior("destructive") { press, disabled in
            AnyView(
                ToyboxDestructiveButton("Delete song…", previewPressed: press) {}
                    .disabled(disabled)
            )
        }
    }

    @MainActor
    @Test("a parent fade suppresses the round icon's own disabled dim")
    func parentFadeSuppressesRoundIconDisabledDim() throws {
        let size = CGSize(width: 80, height: 80)
        func canvas(disabled: Bool, parentFades: Bool) -> some View {
            ToyboxRoundIconButton(systemImage: "xmark", accessibilityLabel: "Close") {}
                .disabled(disabled)
                .environment(\.toyboxParentFadesDisabledControls, parentFades)
                .frame(width: size.width, height: size.height)
                .toyboxSurface()
        }
        let enabled = try rasterizeHostedView(
            canvas(disabled: false, parentFades: false), size: size, colorScheme: .light
        )
        let disabled = try rasterizeHostedView(
            canvas(disabled: true, parentFades: false), size: size, colorScheme: .light
        )
        let parentFaded = try rasterizeHostedView(
            canvas(disabled: true, parentFades: true), size: size, colorScheme: .light
        )
        #expect(
            differingPixelFraction(disabled, enabled) > 0.005,
            "the plain disabled round icon must dim itself"
        )
        #expect(
            differingPixelFraction(parentFaded, enabled) <= 0.001,
            "the parent-faded disabled round icon must not apply a second dim"
        )
    }

    @MainActor
    @Test("a parent fade suppresses the pill, outline and destructive disabled dims")
    func parentFadeSuppressesButtonDisabledDims() throws {
        let size = CGSize(width: 220, height: 80)

        func canvas(_ control: AnyView, disabled: Bool, parentFades: Bool) -> some View {
            control
                .disabled(disabled)
                .environment(\.toyboxParentFadesDisabledControls, parentFades)
                .frame(width: size.width, height: size.height)
                .toyboxSurface()
        }

        func assertNoSecondDim(_ name: String, control: AnyView) throws {
            let enabled = try rasterizeHostedView(
                canvas(control, disabled: false, parentFades: false), size: size, colorScheme: .light
            )
            let disabled = try rasterizeHostedView(
                canvas(control, disabled: true, parentFades: false), size: size, colorScheme: .light
            )
            let parentFaded = try rasterizeHostedView(
                canvas(control, disabled: true, parentFades: true), size: size, colorScheme: .light
            )
            #expect(
                differingPixelFraction(disabled, enabled) > 0.005,
                "the plain disabled \(name) must dim itself"
            )
            #expect(
                differingPixelFraction(parentFaded, enabled) <= 0.001,
                "the parent-faded disabled \(name) must not apply a second dim"
            )
        }

        // Flat variants isolate opacity: the default ink pill also removes its
        // shadow while disabled, which is a separate affordance rather than the dim.
        try assertNoSecondDim(
            "ink pill",
            control: AnyView(ToyboxInkPillButton("Play", shadowOffset: ToyboxMetrics.noShadow) {})
        )
        try assertNoSecondDim(
            "outline button",
            control: AnyView(ToyboxOutlineButton("Retry") {})
        )
        try assertNoSecondDim(
            "destructive button",
            control: AnyView(ToyboxDestructiveButton("Delete song…", systemImage: nil) {})
        )
    }

    @MainActor
    @Test("a parent fade suppresses the disabled preview badge's own dim")
    func parentFadeSuppressesPreviewBadgeDisabledDim() throws {
        let size = CGSize(width: 80, height: 80)

        func badge(state: ToyboxPreviewState, parentFades: Bool) -> some View {
            ToyboxPreviewBadge(state: state)
                .environment(\.toyboxParentFadesDisabledControls, parentFades)
                .frame(width: size.width, height: size.height)
                .toyboxSurface()
        }

        let idle = try rasterizeHostedView(badge(state: .idle, parentFades: false), size: size, colorScheme: .light)
        let idleParent = try rasterizeHostedView(
            badge(state: .idle, parentFades: true), size: size, colorScheme: .light
        )
        let disabled = try rasterizeHostedView(
            badge(state: .disabled, parentFades: false), size: size, colorScheme: .light
        )
        let disabledParent = try rasterizeHostedView(
            badge(state: .disabled, parentFades: true), size: size, colorScheme: .light
        )

        #expect(differingPixelFraction(idleParent, idle) <= 0.001, "the flag must not change an enabled badge")
        #expect(
            differingPixelFraction(disabledParent, disabled) > 0.005,
            "the parent-faded disabled badge must not apply its own second dim"
        )
    }

    @MainActor
    @Test("hero ink pill lays out at 300x84 and pressed/disabled differ from resting")
    func heroInkPillGeometryAndStates() throws {
        func heroPill(pressed: Bool, disabled: Bool) -> some View {
            ToyboxInkPillButton(
                "Start",
                systemImage: "play.fill",
                minWidth: 300,
                minHeight: 84,
                shadowOffset: ToyboxMetrics.confirmShadow,
                previewPressed: pressed
            ) {}
            .disabled(disabled)
        }

        // Layout: the 300×84 hero geometry, not the 48pt default pill.
        let host = NSHostingView(rootView: AnyView(heroPill(pressed: false, disabled: false)))
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width >= 300, "hero pill laid out at \(host.fittingSize.width)pt wide")
        #expect(host.fittingSize.height >= 84, "hero pill laid out at \(host.fittingSize.height)pt high")

        let size = CGSize(width: 360, height: 140)
        func canvas(pressed: Bool, disabled: Bool) -> some View {
            heroPill(pressed: pressed, disabled: disabled)
                .frame(width: size.width, height: size.height)
                .toyboxSurface()
        }
        let resting = try rasterizeHostedView(
            canvas(pressed: false, disabled: false), size: size, colorScheme: .light
        )
        let pressed = try rasterizeHostedView(
            canvas(pressed: true, disabled: false), size: size, colorScheme: .light
        )
        let disabled = try rasterizeHostedView(
            canvas(pressed: false, disabled: true), size: size, colorScheme: .light
        )
        #expect(
            differingPixelFraction(pressed, resting) > 0.005,
            "pressed hero pill (8pt shadow consumed) must differ from resting"
        )
        #expect(
            differingPixelFraction(disabled, resting) > 0.005,
            "disabled hero pill must differ from resting"
        )
    }

    @MainActor
    private func assertPressBehavior(
        _ name: String,
        make: @MainActor (_ press: Bool, _ disabled: Bool) -> AnyView
    ) throws {
        let resting = try rasterizePressCanvas(make(false, false))
        let pressed = try rasterizePressCanvas(make(true, false))
        let disabled = try rasterizePressCanvas(make(false, true))

        // The mint marker is the only mint ink and trails the button, so it
        // anchors the button columns and detects WIDTH reflow; the sky marker
        // is the only sky ink and hangs under the HStack, detecting HEIGHT
        // reflow (centered layouts would hide height-only reflow). Both must
        // keep their exact bounding rect AND their pixels.
        let restingMint = try #require(
            Self.markerBounds(of: resting, matching: Self.isMarkerMint),
            "\(name): mint marker swatch not found in resting render"
        )
        let restingSky = try #require(
            Self.markerBounds(of: resting, matching: Self.isMarkerSky),
            "\(name): sky marker swatch not found in resting render"
        )
        let buttonColumns = 0..<Int(restingMint.minX)
        #expect(
            differingFraction(pressed, resting, columns: buttonColumns) > 0.005,
            "\(name): pressed render must differ from resting"
        )
        #expect(
            differingFraction(disabled, resting, columns: buttonColumns) > 0.005,
            "\(name): disabled render must differ from resting"
        )
        for (state, label) in [(pressed, "pressed"), (disabled, "disabled")] {
            for (isMarker, restingRect, colorName) in [
                (Self.isMarkerMint, restingMint, "mint"),
                (Self.isMarkerSky, restingSky, "sky")
            ] {
                let rect = try #require(
                    Self.markerBounds(of: state, matching: isMarker),
                    "\(name): \(colorName) marker swatch not found in \(label) render"
                )
                #expect(
                    rect == restingRect,
                    "\(name): \(colorName) marker rect moved in \(label) render — parent layout reflowed"
                )
                #expect(
                    regionIdentical(state, resting, region: restingRect),
                    "\(name): \(colorName) marker pixels changed in \(label) render — parent layout reflowed"
                )
            }
        }
    }

    @MainActor
    private func rasterizePressCanvas(_ button: some View) throws -> RasterBitmap {
        try rasterizeHostedView(
            pressCanvas(button: { button }),
            size: Self.pressCanvasSize,
            colorScheme: .light
        )
    }

    private func pressCanvas<Sample: View>(@ViewBuilder button: () -> Sample) -> some View {
        // Top-leading anchored sibling flow: the mint marker trails the button
        // by exactly the 16pt spacing (width reflow relocates it) and the sky
        // marker sits directly under the HStack (height reflow relocates it) —
        // centering would let a height-only reflow split evenly above/below
        // and go invisible. The 16pt gap also keeps the resting 4pt hard
        // shadow clear of the asserted mint marker region.
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                button()
                RoundedRectangle(cornerRadius: 4)
                    .fill(ToyboxCandy.mint.color)
                    .frame(width: Self.markerSide, height: Self.markerSide)
            }
            RoundedRectangle(cornerRadius: 4)
                .fill(Color(hex: 0x6BB2FF))
                .frame(width: Self.markerSide, height: Self.markerSide)
        }
        .frame(
            width: Self.pressCanvasSize.width,
            height: Self.pressCanvasSize.height,
            alignment: .topLeading
        )
        .background(Color(hex: 0xFFFFFF))
    }

    /// Bounding rect of the marker swatch pixels matching `isMarker`.
    private static func markerBounds(
        of bitmap: RasterBitmap,
        matching isMarker: (RasterPixel) -> Bool
    ) -> CGRect? {
        var minX = bitmap.width, minY = bitmap.height
        var maxX = -1, maxY = -1
        for y in 0..<bitmap.height {
            for x in 0..<bitmap.width where isMarker(bitmap.pixel(at: y * bitmap.width + x)) {
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= 0 else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// Wide tolerance covers rasterization color drift; nothing else in the
    /// canvas comes near this hue.
    private static func isMarkerMint(_ pixel: RasterPixel) -> Bool {
        abs(Int(pixel.red) - 0x35) <= 40
            && abs(Int(pixel.green) - 0xD6) <= 40
            && abs(Int(pixel.blue) - 0xAE) <= 40
    }

    /// Sky marker (#6BB2FF). The blue floor (>= 215) keeps this predicate
    /// disjoint from the mint one, so no pixel can match both swatches.
    private static func isMarkerSky(_ pixel: RasterPixel) -> Bool {
        abs(Int(pixel.red) - 0x6B) <= 40
            && abs(Int(pixel.green) - 0xB2) <= 40
            && abs(Int(pixel.blue) - 0xFF) <= 40
    }

#if DEBUG
    // MARK: - Actions gallery (references the DEBUG-only gallery section)

    // Height keeps the same content headroom the 1400pt canvas had before the
    // outer 20pt padding was added.
    private static let gallerySize = CGSize(width: 1280, height: 1440)

    @MainActor
    @Test("actions gallery renders light and dark and writes labeled PNGs")
    func actionsGalleryRendersLightAndDarkWithPNGArtifacts() throws {
        let directory = Self.artifactDirectory()
        let lightURL = directory.appendingPathComponent("actions-light.png")
        let darkURL = directory.appendingPathComponent("actions-dark.png")

        // The outer 20pt padding gives the slab hard shadows clearance on all
        // four sides; the infinite frame + `.toyboxSurface()` paints ground over
        // every pixel — otherwise the centered section leaves transparent bands
        // and the edge-clipping check would compare transparent to transparent.
        let light = try rasterizeHostedView(
            ToyboxActionsGallerySection()
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toyboxSurface(),
            size: Self.gallerySize,
            colorScheme: .light,
            outputURL: lightURL
        )
        let dark = try rasterizeHostedView(
            ToyboxActionsGallerySection()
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
                Self.borderPixels(of: bitmap).allSatisfy { channelDelta($0, groundPixel) <= 12 },
                "\(label) actions gallery content clipped at a canvas edge"
            )
        }

        let minimumInk = Int(Self.gallerySize.width * Self.gallerySize.height / 50)
        for (bitmap, label) in [(light, "light"), (dark, "dark")] {
            let background = bitmap.pixel(at: 0)
            let ink = bitmap.count { channelDelta($0, background) > 12 }
            #expect(ink > minimumInk, "\(label) render has no ink")
        }
        #expect(differingPixelFraction(light, dark) > 0.05, "actions gallery light and dark renders must differ")

        for url in [lightURL, darkURL] {
            let data = try #require(try? Data(contentsOf: url), "missing PNG at \(url.path)")
            #expect(data.count > 8, "PNG at \(url.path) is empty")
        }
    }

    /// The four 1px canvas border edges: top and bottom rows, left and right columns.
    private static func borderPixels(of bitmap: RasterBitmap) -> [RasterPixel] {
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

    /// Honors `TOYBOX_ARTIFACT_DIR` (xcodebuild forwards `TEST_RUNNER_`-prefixed
    /// env vars stripped of the prefix); falls back to a clean temp directory.
    private static func artifactDirectory() -> URL {
        if let custom = ProcessInfo.processInfo.environment["TOYBOX_ARTIFACT_DIR"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("toybox-artifacts", isDirectory: true)
    }

    @MainActor
    @Test("actions gallery: every round icon button exposes its label as help")
    func roundIconButtonsExposeLabelAsHelp() throws {
        let viewport = CGSize(width: 1280, height: 1440)
        let frames = hostedAccessibilityFramesAndWindow(
            of: ToyboxActionsGallerySection()
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toyboxSurface(),
            viewport: viewport
        ).frames
        for (label, expectedCount) in [("Restart", 3), ("Pause", 2), ("Metronome click", 1)] {
            let buttons = frames.filter { $0.label == label }
            #expect(
                buttons.count == expectedCount,
                "expected \(expectedCount) “\(label)” round buttons, found \(buttons.count)"
            )
            for button in buttons {
                #expect(button.help == label, "“\(label)”: AXHelp \(button.help ?? "nil")")
            }
        }
    }
#endif // DEBUG

    // MARK: - Hosted accessibility

    @MainActor
    @Test("hosted accessibility tree exposes visible labels and the explicit icon label")
    func hostedAccessibilityExposesButtonLabels() {
        let viewport = CGSize(width: 560, height: 400)
        let canvas = VStack(alignment: .leading, spacing: 16) {
            ToyboxInkPillButton("Play", systemImage: "play.fill") {}
            ToyboxOutlineButton("Retry", systemImage: "arrow.clockwise") {}
            ToyboxRoundIconButton(systemImage: "arrow.counterclockwise", accessibilityLabel: "Restart") {}
            ToyboxDestructiveButton("Delete song…") {}
        }
        .padding(24)
        .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)
        .toyboxSurface()

        let dump = hostedAccessibilityLabels(of: canvas, viewport: viewport)
        for label in ["Play", "Retry", "Restart", "Delete song…"] {
            #expect(
                dump.labels.contains(label),
                "missing accessibility label “\(label)”; tree exposed: \(dump.nodeKinds)"
            )
        }
    }
#endif // os(macOS)
}

#if os(macOS)
@Suite("Toybox slab hit geometry")
struct ToyboxSlabHitTests {
    @MainActor
    @Test("pressed slab hit target stays in the unshifted shape; shadow strips stay inert")
    func pressedSlabHitTargetStaysUnshifted() throws {
        final class HitLog {
            var count = 0
        }
        let log = HitLog()
        let viewport = CGSize(width: 120, height: 80)

        func makeCanvas(pressed: Bool) -> AnyView {
            AnyView(
                Button(
                    action: { log.count += 1 },
                    label: {
                        Text("Play")
                            .font(ToyboxType.button)
                            .foregroundStyle(ToyboxTheme.light.ink)
                            .frame(width: 100, height: 48)
                            .toyboxSlab(
                                fill: ToyboxTheme.light.card,
                                cornerRadius: 24,
                                shadowOffset: ToyboxMetrics.smallShadow,
                                isPressed: pressed
                            )
                    }
                )
                .buttonStyle(.plain)
                .frame(width: viewport.width, height: viewport.height, alignment: .topLeading)
                .environment(\.colorScheme, .light)
            )
        }

        // The slab occupies view points x: 0...100, y: 0...48. Window points
        // are bottom-left-flipped. x=102,y=24 is inside the 4pt shadow strip
        // (and inside the shifted pressed artwork), but outside the control's
        // unshifted rounded shape; x=3,y=24 is the strip the pressed artwork
        // vacates, while the stable hit target must remain clickable there.
        let center = NSPoint(x: 50, y: 80 - 24)
        let rightShadowStrip = NSPoint(x: 102, y: 80 - 24)
        let leftVacatedStrip = NSPoint(x: 3, y: 80 - 24)

        try withMountedWindow(of: makeCanvas(pressed: false), viewport: viewport) { window in
            dispatchClick(at: center, in: window)
            #expect(log.count == 1, "resting slab center must be clickable")

            dispatchClick(at: rightShadowStrip, in: window)
            #expect(log.count == 1, "resting shadow strip must not be clickable")
        }

        log.count = 0
        try withMountedWindow(of: makeCanvas(pressed: true), viewport: viewport) { window in
            dispatchClick(at: leftVacatedStrip, in: window)
            #expect(log.count == 1, "pressed hit target must not move with the artwork")

            dispatchClick(at: rightShadowStrip, in: window)
            #expect(log.count == 1, "shifted pressed artwork outside the hit target must not click")
        }
    }
}

// MARK: - Pixel comparison helpers (file-private; shared shape with ToyboxDesignSystemTests)

private func channelDelta(_ a: RasterPixel, _ b: RasterPixel) -> Int {
    abs(Int(a.red) - Int(b.red))
        + abs(Int(a.green) - Int(b.green))
        + abs(Int(a.blue) - Int(b.blue))
}

/// Fraction of pixels differing (channel delta > 24) across `columns`.
private func differingFraction(_ a: RasterBitmap, _ b: RasterBitmap, columns: Range<Int>) -> Double {
    guard a.width == b.width, a.height == b.height, !columns.isEmpty else { return 1 }
    var differing = 0
    for y in 0..<a.height {
        for x in columns where channelDelta(a.pixel(at: y * a.width + x), b.pixel(at: y * b.width + x)) > 24 {
            differing += 1
        }
    }
    let total = a.height * columns.count
    return Double(differing) / Double(total)
}

/// Whole-pixel identity of `region` (2-channel-unit tolerance for antialiasing
/// jitter between two mounts of identical layout).
private func regionIdentical(_ a: RasterBitmap, _ b: RasterBitmap, region: CGRect) -> Bool {
    guard a.width == b.width, a.height == b.height else { return false }
    let xRange = max(0, Int(region.minX))..<min(a.width, Int(region.maxX) + 1)
    let yRange = max(0, Int(region.minY))..<min(a.height, Int(region.maxY) + 1)
    for y in yRange {
        for x in xRange
        where channelDelta(a.pixel(at: y * a.width + x), b.pixel(at: y * b.width + x)) > 2 {
            return false
        }
    }
    return true
}

private func differingPixelFraction(_ a: RasterBitmap, _ b: RasterBitmap) -> Double {
    guard a.pixelCount == b.pixelCount, a.pixelCount > 0 else { return 1 }
    let differing = (0..<a.pixelCount).filter { channelDelta(a.pixel(at: $0), b.pixel(at: $0)) > 24 }.count
    return Double(differing) / Double(a.pixelCount)
}
#endif
