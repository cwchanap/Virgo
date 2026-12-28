// VirgoTests/ToyboxTypeAccessibilityTests.swift
import SwiftUI
import Testing
@testable import Virgo

@Suite("Toybox type accessibility")
struct ToyboxTypeAccessibilityTests {
    @Test("semantic role sizes and digit behavior survive the scalable-font representation")
    func typeRoleSpecs() {
        #expect(ToyboxType.display == ToyboxFontSpec(size: 44, weight: .black))
        #expect(ToyboxType.cardTitle == ToyboxFontSpec(size: 21, weight: .extraBold))
        #expect(ToyboxType.body == ToyboxFontSpec(size: 15, weight: .medium))
        #expect(ToyboxType.bodyStrong == ToyboxFontSpec(size: 15, weight: .extraBold))
        #expect(ToyboxType.caption == ToyboxFontSpec(size: 14, weight: .medium))
        #expect(ToyboxType.largeScore.monospacedDigits)
        #expect(ToyboxType.label == ToyboxFontSpec(size: 12, weight: .extraBold))
        #expect(ToyboxType.button == ToyboxFontSpec(size: 16, weight: .extraBold))
        #expect(ToyboxType.statLabel == ToyboxFontSpec(size: 10, weight: .extraBold))
    }

#if canImport(UIKit)
    @MainActor
    @Test("Toybox fonts scale once with Dynamic Type on iOS")
    func toyboxFontScalesOnceWithDynamicType() throws {
        func renderedWidth(for dynamicTypeSize: DynamicTypeSize) throws -> Int {
            let renderer = ImageRenderer(
                content: Text("VIRGO 128")
                    .font(ToyboxType.body)
                    .environment(\.dynamicTypeSize, dynamicTypeSize)
            )
            renderer.scale = 1
            return try #require(renderer.cgImage, "Dynamic Type probe must render").width
        }

        let standard = try renderedWidth(for: .large)
        let accessibility = try renderedWidth(for: .accessibility1)
        let ratio = Double(accessibility) / Double(standard)
        #expect(standard > 40, "probe image is too narrow to be the rendered text (\(standard)px)")
        // Body scaling is 17→27pt at these two stops (~1.59×). A ratio near 1
        // means the CTFont bridge stayed fixed; near 2.5 would mean the size was
        // scaled once by ScaledMetric and again by SwiftUI.
        #expect(ratio > 1.3, "Toybox font did not scale up with Dynamic Type (ratio \(ratio))")
        #expect(ratio < 2.0, "Toybox font appears to double-scale with Dynamic Type (ratio \(ratio))")
    }

    /// Text-bearing surfaces keep their mockup height at the default size
    /// but must grow (minHeight, not fixed height) when Dynamic Type scales
    /// their text, instead of painting the scaled text outside the surface.
    @MainActor
    @Test("stat tile and chip grow with Dynamic Type instead of clipping text")
    func textSurfacesGrowWithDynamicType() throws {
        func renderedHeight<V: View>(of view: V, dynamicTypeSize: DynamicTypeSize) throws -> Int {
            let renderer = ImageRenderer(
                content: view.environment(\.dynamicTypeSize, dynamicTypeSize)
            )
            renderer.scale = 1
            return try #require(renderer.cgImage, "surface probe must render").height
        }

        let tileStandard = try renderedHeight(
            of: ToyboxStatTile(label: "Best score", value: "128450"),
            dynamicTypeSize: .large
        )
        let tileScaled = try renderedHeight(
            of: ToyboxStatTile(label: "Best score", value: "128450"),
            dynamicTypeSize: .accessibility3
        )
        #expect(
            (58...62).contains(tileStandard),
            "default-size tile must keep its 60pt mockup height (got \(tileStandard))"
        )
        #expect(
            tileScaled > tileStandard + 10,
            "tile must grow with Dynamic Type (standard \(tileStandard), scaled \(tileScaled))"
        )

        let chipStandard = try renderedHeight(of: ToyboxChip("140 BPM"), dynamicTypeSize: .large)
        let chipScaled = try renderedHeight(of: ToyboxChip("140 BPM"), dynamicTypeSize: .accessibility3)
        #expect(
            (30...34).contains(chipStandard),
            "default-size chip must keep its 32pt mockup height (got \(chipStandard))"
        )
        #expect(
            chipScaled > chipStandard + 8,
            "chip must grow with Dynamic Type (standard \(chipStandard), scaled \(chipScaled))"
        )
    }

    @MainActor
    @Test("dock icon row grows with Dynamic Type instead of clipping its scaled symbols")
    func dockIconRowGrowsWithDynamicType() throws {
        func renderedHeight(for dynamicTypeSize: DynamicTypeSize) throws -> Int {
            let renderer = ImageRenderer(
                content: ToyboxDock(selection: .songs, onSelect: { _ in })
                    .frame(width: 320)
                    .environment(\.dynamicTypeSize, dynamicTypeSize)
            )
            renderer.scale = 1
            return try #require(renderer.cgImage, "dock probe must render").height
        }

        let standard = try renderedHeight(for: .large)
        let scaled = try renderedHeight(for: .accessibility3)
        #expect(
            scaled > standard,
            "dock icon row must grow with Dynamic Type (standard \(standard)px, scaled \(scaled)px)"
        )
    }

    /// HPA-1014 hero wordmark: at accessibility sizes the 156pt text must
    /// grow the slab past its 200pt minimum height (the sticker uses
    /// minHeight, and `.toyboxSlab` sizes to content) instead of being
    /// clipped into a fixed-height frame and overlapping the tagline — the
    /// pre-fix Start screen wrapped it in `.scaleEffect` + fixed
    /// `frame(height:)`, which kept layout at 200pt while text overflowed.
    @MainActor
    @Test("hero VIRGO sticker grows with Dynamic Type instead of clipping into its 200pt minimum")
    func heroStickerGrowsWithDynamicType() throws {
        func renderedSize(dynamicTypeSize: DynamicTypeSize) throws -> (width: Int, height: Int) {
            let renderer = ImageRenderer(
                content: ToyboxSticker.virgoHero()
                    .environment(\.dynamicTypeSize, dynamicTypeSize)
            )
            renderer.scale = 1
            let image = try #require(renderer.cgImage, "hero probe must render")
            return (image.width, image.height)
        }

        let standard = try renderedSize(dynamicTypeSize: .large)
        let scaled = try renderedSize(dynamicTypeSize: .accessibility3)
        // Rotated (−3°) 200pt-tall slab renders a ~234pt bounding box.
        #expect(
            standard.height > 180,
            "default-size hero probe must render the 200pt wordmark (got \(standard.height)px)"
        )
        #expect(
            scaled.height > standard.height + 20,
            "hero must grow with Dynamic Type (standard \(standard.height)px, scaled \(scaled.height)px)"
        )
        #expect(
            scaled.width > standard.width,
            "hero must widen with Dynamic Type (standard \(standard.width)px, scaled \(scaled.width)px)"
        )
    }

    /// HPA-1014 constrained Start-screen proof on a UIKit host (iPad):
    /// the REAL MainMenuView start branch in a fixed narrow viewport with
    /// genuinely enlarged text must keep hero + eyebrow + tagline + Start
    /// pill + debug clear inside the viewport, in order, without overlap.
    ///
    /// Measurement is an in-process LAYER-GEOMETRY probe, not accessibility:
    /// SwiftUI vends an EMPTY accessibility tree in-process on iPad
    /// simulators (measured: hosting view reports 0 AX elements and no
    /// per-element UIViews — text/pill render as layers), so the previous
    /// AX walk failed with zero heights and proved nothing. Instead this
    /// walks the hosted view's layer tree (which works in-process) and
    /// reads element frames from the scroll content layer's direct
    /// CGDrawingLayer sublayers, in document order (eyebrow, hero,
    /// tagline, Start label, clear), plus the pill's 300pt background
    /// CALayer. FAIL FAST: a missing/short layer probe records an issue —
    /// an empty tree can never pass by comparing zero heights.
    /// (The clear button's 44pt target has no background layer — its
    /// transparent frame carries no layer — so target height stays proven
    /// by the macOS AX hosted suite; here its text frame containment and
    /// order are asserted.)
    @MainActor
    @Test("constrained Start screen fits viewport at narrow width with accessibility text")
    func constrainedStartScreenFitsViewportWithAccessibilityText() throws {
        let narrowLarge = try layerFrames(
            viewport: CGSize(width: 320, height: 832),
            dynamicTypeSize: .large
        )
        assertStartScreenFits(
            narrowLarge,
            viewport: CGSize(width: 320, height: 832),
            context: "320pt at large text"
        )

        // The binding narrow+enlarged combination: 320pt wide AND
        // accessibility3 text. Genuinely enlarged on this UIKit host
        // (proven below), so the hero slab growing past its scaled
        // minimum, the wrapping tagline, and the 300pt pill must all
        // stay inside the 320pt viewport. Accessibility cases use a
        // taller viewport (1100pt): at accessibility3 the scroll
        // content measures ~886pt (320pt) / ~928pt (520pt) tall, so at
        // 832pt the debug-clear row sits legitimately below the fold
        // in the ScrollView — taller height keeps the WIDTH constraint
        // (the thing under test) without confounding it with scrolling.
        // Hero scale stays width-bound at both widths either way.
        let narrowAccessibility = try layerFrames(
            viewport: CGSize(width: 320, height: 1100),
            dynamicTypeSize: .accessibility3
        )
        assertStartScreenFits(
            narrowAccessibility,
            viewport: CGSize(width: 320, height: 1100),
            context: "320pt at accessibility3"
        )

        let wideLarge = try layerFrames(
            viewport: CGSize(width: 520, height: 832),
            dynamicTypeSize: .large
        )
        let wideAccessibility = try layerFrames(
            viewport: CGSize(width: 520, height: 1100),
            dynamicTypeSize: .accessibility3
        )
        assertStartScreenFits(
            wideAccessibility,
            viewport: CGSize(width: 520, height: 1100),
            context: "520pt at accessibility3"
        )

        // Genuine enlargement in THIS host (same 520pt width; hero scale
        // is width-bound at both heights): the hero must be taller at
        // accessibility size than at large.
        #expect(
            wideAccessibility.hero.height > wideLarge.hero.height,
            "accessibility hero height \(wideAccessibility.hero.height)pt must exceed large \(wideLarge.hero.height)pt"
        )
        #expect(
            narrowAccessibility.hero.height > narrowLarge.hero.height,
            "320pt hero \(narrowAccessibility.hero.height)pt must exceed large \(narrowLarge.hero.height)pt"
        )
    }

    /// Hosts the real MainMenuView at `viewport`, lays out, then reads
    /// element frames from the layer tree. Throws (fails the test) when
    /// the probe finds nothing — never returns zero frames to compare.
    @MainActor
    private func layerFrames(
        viewport: CGSize,
        dynamicTypeSize: DynamicTypeSize
    ) throws -> StartScreenLayerFrames {
        let container = TestContainer.ephemeralContainer()
        let canvas = MainMenuView(metronomeControls: .silent())
            .environmentObject(MetronomeEngine(audioDriver: RecordingAudioDriver()))
            .environmentObject(PracticeSettingsService())
            .modelContainer(container.container)
            .environment(\.dynamicTypeSize, dynamicTypeSize)
            .frame(width: viewport.width, height: viewport.height)
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene }).first else {
            throw ProbeError.noWindowScene
        }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: viewport)
        let hostingController = UIHostingController(rootView: canvas)
        window.rootViewController = hostingController
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        // Layout settles asynchronously; poll until the probe finds the
        // scroll content layer (bounded, never a fixed sleep).
        let deadline = Date().addingTimeInterval(10)
        var frames: StartScreenLayerFrames?
        while frames == nil, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            hostingController.view.layoutIfNeeded()
            window.layoutIfNeeded()
            frames = StartScreenLayerGeometry.measureStartLayerFrames(in: hostingController.view)
        }
        return try #require(
            frames,
            "layer probe found no Start-screen drawing layers (empty tree must not pass)"
        )
    }

    private enum ProbeError: Error {
        case noWindowScene
    }

    @MainActor
    private func assertStartScreenFits(
        _ frames: StartScreenLayerFrames,
        viewport: CGSize,
        context: String
    ) {
        // Fail fast on any degenerate (empty) measurement.
        for (name, rect) in [
            ("eyebrow", frames.eyebrow), ("hero", frames.hero),
            ("tagline", frames.tagline), ("pill", frames.pill), ("clear", frames.clear)
        ] {
            #expect(
                rect.width > 0 && rect.height > 0,
                "\(context): \(name) measured empty (\(rect)) — probe failure"
            )
        }

        // Viewport containment (1pt tolerance): frames inside 0,0,viewport
        // in scroll-content coordinates.
        let bounds = CGRect(origin: .zero, size: viewport)
        for (name, elementFrame) in [
            ("eyebrow", frames.eyebrow),
            ("hero", frames.hero),
            ("tagline", frames.tagline),
            ("pill", frames.pill),
            ("clear", frames.clear)
        ] {
            #expect(
                bounds.contains(elementFrame),
                "\(context): \(name) frame \(elementFrame) escapes viewport \(bounds)"
            )
        }

        // Order + no overlap (content coordinates are top-origin:
        // each element ends (maxY) at or above the next one's start).
        let ordered = [frames.eyebrow, frames.hero, frames.tagline, frames.pill, frames.clear]
        for index in ordered.indices.dropFirst() {
            let previous = ordered[index - 1]
            let current = ordered[index]
            #expect(
                previous.maxY <= current.minY + 1,
                "\(context): elements overlap at index \(index): \(previous) vs \(current)"
            )
        }
        #expect(
            frames.pill.width <= viewport.width && frames.pill.width >= 290,
            "\(context): Start pill must fit at 300pt inside the column; got \(frames.pill.width)pt"
        )
    }

    @MainActor
    @Test("stacked gameplay transport fits at accessibility text sizes")
    func stackedGameplayTransportFitsAtAccessibilityTextSizes() throws {
        let standard = try gameplayTransportRenderedSize(for: .large)
        let accessibility = try gameplayTransportRenderedSize(for: .accessibility3)
        #expect(standard.width <= 334, "default transport rendered \(standard.width)pt wide")
        #expect(
            accessibility.width <= 334,
            "accessibility3 transport rendered \(accessibility.width)pt wide"
        )
        #expect(accessibility.height > standard.height)
        let fastStandard = try gameplayTransportRenderedSize(for: .large, speed: 1.5)
        let fastAccessibility = try gameplayTransportRenderedSize(for: .accessibility3, speed: 1.5)
        #expect(
            fastStandard.width <= 334,
            "150% transport rendered \(fastStandard.width)pt wide at large text"
        )
        #expect(
            fastAccessibility.width <= 334,
            "150% transport rendered \(fastAccessibility.width)pt wide at accessibility3"
        )
        try assertSpeedReadoutGrowth(
            baselineHeight: accessibility.height,
            fastHeight: fastAccessibility.height
        )
    }

    @MainActor
    @Test("compact gameplay header fits at accessibility text sizes")
    func compactGameplayHeaderFitsAtAccessibilityTextSizes() throws {
        let chart = Chart(difficulty: .medium, level: 50)
        let song = Song(
            title: "Accessibility Song",
            artist: "Accessibility Artist",
            bpm: 120,
            duration: "2:00",
            genre: "Render Test",
            charts: [chart]
        )
        chart.song = song
        let header = GameplayHeaderView(
            track: DrumTrack(chart: chart),
            viewModel: nil,
            onDismiss: {}
        )
        .environment(\.dynamicTypeSize, .accessibility3)
        let renderer = ImageRenderer(content: header)
        renderer.proposedSize = ProposedViewSize(width: 334, height: nil)
        renderer.scale = 1
        let image = try #require(renderer.cgImage, "header probe must render")
        #expect(image.width <= 334, "accessibility3 header rendered \(image.width)pt wide")
    }
#endif
}

#if canImport(UIKit)
extension ToyboxTypeAccessibilityTests {
    @MainActor
    @Test("dock icon row keeps the selection pill margin visible at accessibility3")
    func dockSelectionPillMarginVisibleAtAccessibility3() throws {
        let schemes = [
            DockSchemeProbe(scheme: .light, label: "light", hex: .light),
            DockSchemeProbe(scheme: .dark, label: "dark", hex: .dark)
        ]
        let destinations: [(AppDestination, ToyboxCandy)] = [
            (.songs, .tomato),
            (.metronome, .sky)
        ]
        for schemeProbe in schemes {
            for selection in [AppDestination.songs, AppDestination.metronome] {
                let dock = ToyboxDock(selection: selection, onSelect: { _ in })
                    .frame(width: 320)
                    .environment(\.colorScheme, schemeProbe.scheme)
                    .environment(\.dynamicTypeSize, .accessibility3)
                let renderer = ImageRenderer(content: dock)
                renderer.scale = 1
                let image = try #require(renderer.cgImage, "dock raster probe must render")
                let raster = try dockRaster(from: image)
                for (destination, candy) in destinations {
                    let probe = DockTileProbe(
                        candy: candy,
                        destination: destination,
                        selection: selection,
                        schemeLabel: schemeProbe.label,
                        hex: schemeProbe.hex
                    )
                    try assertDockTilePillMargin(probe, raster: raster)
                }
            }
        }
    }
}
#endif

@MainActor
private func gameplayTransportRenderedSize(
    for dynamicTypeSize: DynamicTypeSize,
    speed: Double = 1.0
) throws -> (width: Int, height: Int) {
    let settings = PracticeSettingsService()
    settings.setSpeed(speed)
    let controls = GameplayControlsView(
        track: DrumTrack.sampleData.first!,
        isPlaying: .constant(false),
        playbackProgress: .constant(0.3),
        metronome: MetronomeEngine(),
        practiceSettings: settings,
        cachedTrackDuration: 180,
        onPlayPause: {},
        onRestart: {},
        onSkipToEnd: {},
        onSpeedChange: { _ in }
    )
    .environment(\.dynamicTypeSize, dynamicTypeSize)
    let renderer = ImageRenderer(content: controls)
    renderer.proposedSize = ProposedViewSize(width: 334, height: nil)
    renderer.scale = 1
    let image = try #require(renderer.cgImage, "transport probe must render")
    return (image.width, image.height)
}

#if canImport(UIKit)
/// Between speeds 1.0 and 1.5 only the readout text and the single-line
/// slider value change (same character count), so the bar height delta is the
/// readout row's growth. A line-limited readout would grow ~0 and fail.
@MainActor
private func assertSpeedReadoutGrowth(baselineHeight: Int, fastHeight: Int) throws {
    // Text column = 334pt stacked bar minus stackedBar's 2×6pt horizontal
    // padding, the readout's gauge symbol and its 8pt HStack spacing.
    let fastBPM = Int((DrumTrack.sampleData.first!.bpm * 1.5).rounded())
    let gaugeWidth = try renderedSymbolWidth("gauge.with.needle", pointSize: 26)
    let textColumnWidth = 334 - 2 * 6 - gaugeWidth - 8
    let singleLineHeight = try renderedReadoutHeight("100%", width: textColumnWidth)
    let wrappedHeight = try renderedReadoutHeight(
        "150% · \(fastBPM) BPM",
        width: textColumnWidth
    )
    #expect(
        wrappedHeight > singleLineHeight + 1,
        "150% readout must wrap at \(textColumnWidth)pt: \(singleLineHeight) vs \(wrappedHeight)"
    )
    let growth = CGFloat(fastHeight - baselineHeight)
    #expect(
        growth >= wrappedHeight - singleLineHeight - 1,
        "150% bar grew \(growth)pt; wrapped readout needs \(wrappedHeight - singleLineHeight)pt"
    )
}

@MainActor
private func renderedSymbolWidth(_ systemName: String, pointSize: CGFloat) throws -> CGFloat {
    let renderer = ImageRenderer(
        content: Image(systemName: systemName).font(.system(size: pointSize))
    )
    renderer.scale = 1
    let image = try #require(renderer.cgImage, "symbol probe must render")
    return CGFloat(image.width)
}

@MainActor
private func renderedReadoutHeight(_ text: String, width: CGFloat) throws -> CGFloat {
    let reference = Text(text)
        .font(ToyboxType.rubik(19, weight: .black).monospacedDigit())
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: width, alignment: .leading)
        .environment(\.dynamicTypeSize, .accessibility3)
    let renderer = ImageRenderer(content: reference)
    renderer.scale = 1
    let image = try #require(renderer.cgImage, "readout reference must render")
    return CGFloat(image.height)
}

/// Element frames read from the scroll content layer (top-origin
/// content coordinates, y increasing downward as laid out).
private struct StartScreenLayerFrames {
    let eyebrow: CGRect
    let hero: CGRect
    let tagline: CGRect
    let pill: CGRect
    let clear: CGRect
}

private enum StartScreenLayerGeometry {
    /// Finds the scroll content layer — the layer whose DIRECT sublayers
    /// include the screen's CGDrawingLayers (text renders are drawing
    /// layers with contents; decorative ring layers carry none) — and
    /// maps them, in document order, to eyebrow / hero / tagline /
    /// Start-label / clear, with the pill from its wide background layer.
    static func measureStartLayerFrames(in view: UIView) -> StartScreenLayerFrames? {
        guard let contentLayer = firstLayer(in: view.layer, where: { layer in
            (layer.sublayers ?? []).filter { $0.contents != nil }.count >= 5
        }) else { return nil }
        let sublayers = contentLayer.sublayers ?? []
        let drawingIndices = sublayers.indices.filter { sublayers[$0].contents != nil }
        guard drawingIndices.count >= 5 else { return nil }
        // Unrotated drawings: frame == layout rect. The hero TEXT drawing
        // is not usable as the hero frame: its layer is a rotation
        // bounding box (−3° sticker) whose bounds also overflow the slab
        // layout (line-box/ink extent), falsely overlapping neighbours
        // at accessibility sizes (measured at 520pt AX3). The hero's
        // LAYOUT rect is its slab layer between the eyebrow and hero-text
        // drawings — SwiftUI paints the slab twice (fill + outline) at
        // identical geometry plus an offset shadow once, so the repeated
        // unrotated rect (bounds size at frame center) is the layout.
        func unrotatedRect(of layer: CALayer) -> CGRect {
            CGRect(
                x: layer.frame.midX - layer.bounds.width / 2,
                y: layer.frame.midY - layer.bounds.height / 2,
                width: layer.bounds.width,
                height: layer.bounds.height
            )
        }
        let eyebrowIndex = drawingIndices[0]
        let heroTextIndex = drawingIndices[1]
        let taglineIndex = drawingIndices[2]
        let slabCandidates = sublayers[(eyebrowIndex + 1)..<taglineIndex]
            .filter { $0.contents == nil }
            .map(unrotatedRect)
        var slabCounts: [String: (rect: CGRect, count: Int)] = [:]
        for rect in slabCandidates {
            let key = "\(rect.origin.x):\(rect.origin.y):\(rect.width):\(rect.height)"
            slabCounts[key, default: (rect, 0)].count += 1
        }
        let hero = slabCounts.values.max { $0.count < $1.count }?.rect
            ?? unrotatedRect(of: sublayers[heroTextIndex])
        let tagline = sublayers[taglineIndex].frame
        // Pill: the 300pt-minimum background layer (>=290 wide, >=80 tall)
        // below the tagline; its shadow sibling shares the size — the
        // offset shadow sits lower (larger minY) than the resting pill.
        guard let pill = sublayers
            .filter({ $0.frame.width >= 290 && $0.frame.height >= 80 && $0.frame.minY > tagline.minY })
            .min(by: { $0.frame.minY < $1.frame.minY })?.frame else { return nil }
        return StartScreenLayerFrames(
            eyebrow: sublayers[eyebrowIndex].frame,
            hero: hero,
            tagline: tagline,
            pill: pill,
            clear: sublayers[drawingIndices[4]].frame
        )
    }

    /// Breadth-first layer search (parents before children).
    private static func firstLayer(in layer: CALayer, where matches: (CALayer) -> Bool) -> CALayer? {
        var queue = [layer]
        var head = 0
        while head < queue.count {
            let current = queue[head]
            head += 1
            if matches(current) { return current }
            queue.append(contentsOf: current.sublayers ?? [])
        }
        return nil
    }
}
#endif
