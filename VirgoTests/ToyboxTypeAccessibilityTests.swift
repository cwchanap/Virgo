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

    /// HPA-1014 constrained Start-screen proof on a UIKit host (iPad/CI):
    /// the REAL MainMenuView start branch in a fixed narrow viewport with
    /// genuinely enlarged text must keep hero + eyebrow + tagline + Start
    /// pill + debug clear inside the viewport, in order, without overlap.
    /// macOS hosts ignore the size override (see above), so this lives on
    /// the UIKit path and is excluded by `#if canImport(UIKit)` on macOS.
    @MainActor
    @Test("constrained Start screen fits viewport at narrow width with accessibility text")
    func constrainedStartScreenFitsViewportWithAccessibilityText() throws {
        let narrowLarge = try accessibilityFrames(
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
        let narrowAccessibility = try accessibilityFrames(
            viewport: CGSize(width: 320, height: 1100),
            dynamicTypeSize: .accessibility3
        )
        assertStartScreenFits(
            narrowAccessibility,
            viewport: CGSize(width: 320, height: 1100),
            context: "320pt at accessibility3"
        )

        let wideLarge = try accessibilityFrames(
            viewport: CGSize(width: 520, height: 832),
            dynamicTypeSize: .large
        )
        let wideAccessibility = try accessibilityFrames(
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
        func heroHeight(_ frames: [AXFrame]) -> CGFloat {
            frames.first { $0.identifier == "logoText" }?.frame.height ?? 0
        }
        #expect(
            heroHeight(wideAccessibility) > heroHeight(wideLarge),
            "accessibility hero height \(heroHeight(wideAccessibility))pt must exceed large \(heroHeight(wideLarge))pt"
        )
        #expect(
            heroHeight(narrowAccessibility) > heroHeight(narrowLarge),
            "320pt AX hero \(heroHeight(narrowAccessibility))pt must exceed large \(heroHeight(narrowLarge))pt"
        )
    }

    private struct AXFrame {
        let identifier: String
        let label: String
        let frame: CGRect
    }

    @MainActor
    private func accessibilityFrames(
        viewport: CGSize,
        dynamicTypeSize: DynamicTypeSize
    ) throws -> [AXFrame] {
        let container = TestContainer.ephemeralContainer()
        let canvas = MainMenuView()
            .environmentObject(MetronomeEngine(audioDriver: RecordingAudioDriver()))
            .environmentObject(PracticeSettingsService())
            .modelContainer(container.container)
            .environment(\.dynamicTypeSize, dynamicTypeSize)
            .frame(width: viewport.width, height: viewport.height)
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene }).first else {
            Issue.record("no UIWindowScene in test host")
            return []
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

        let deadline = Date().addingTimeInterval(5)
        var frames = collectAXFrames(in: hostingController.view)
        while !frames.contains(where: { $0.identifier == "startButton" }), Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            hostingController.view.layoutIfNeeded()
            window.layoutIfNeeded()
            frames = collectAXFrames(in: hostingController.view)
        }
        return frames
    }

    /// Walks BOTH the view hierarchy and explicit accessibility containers.
    /// SwiftUI exposes some screens only through UIView containers whose
    /// `accessibilityElements` is empty (elements live on platform
    /// subviews), so following only `UIAccessibilityElement` children
    /// reports those screens' elements as missing instead of checking
    /// their frames. The visited set (object identity) stops
    /// double-counting anything reached both ways.
    private func collectAXFrames(in view: UIView) -> [AXFrame] {
        var results: [AXFrame] = []
        var visited = Set<ObjectIdentifier>()

        func record(identifier: String, label: String, frame: CGRect) {
            guard !identifier.isEmpty || !label.isEmpty else { return }
            results.append(
                AXFrame(
                    identifier: identifier,
                    label: label,
                    frame: frame
                )
            )
        }

        func walkView(_ view: UIView) {
            guard !view.accessibilityElementsHidden else { return }
            guard visited.insert(ObjectIdentifier(view)).inserted else { return }
            if view.isAccessibilityElement
                || view.accessibilityIdentifier != nil
                || view.accessibilityLabel != nil {
                record(
                    identifier: view.accessibilityIdentifier ?? "",
                    label: view.accessibilityLabel ?? "",
                    frame: view.accessibilityFrame
                )
            }
            // Explicit container children, then platform subviews:
            // SwiftUI hosts use both shapes.
            for element in view.accessibilityElements ?? [] {
                walkElement(element)
            }
            // SwiftUI hosting views also enumerate a separate automation
            // tree (XCUITest's source); include it when provided.
            let automationSelector = NSSelectorFromString("automationElements")
            if view.responds(to: automationSelector),
               let automationElements = view.perform(automationSelector)?
                   .takeUnretainedValue() as? [Any] {
                for element in automationElements {
                    walkElement(element)
                }
            }
            for subview in view.subviews {
                walkView(subview)
            }
        }

        func walkElement(_ element: Any) {
            if let view = element as? UIView {
                walkView(view)
                return
            }
            guard let axElement = element as? UIAccessibilityElement else { return }
            guard visited.insert(ObjectIdentifier(element as AnyObject)).inserted else {
                return
            }
            record(
                identifier: axElement.accessibilityIdentifier ?? "",
                label: axElement.accessibilityLabel ?? "",
                frame: axElement.accessibilityFrame
            )
            for child in axElement.accessibilityElements ?? [] {
                walkElement(child)
            }
        }

        walkView(view)
        return results
    }

    @MainActor
    private func assertStartScreenFits(
        _ frames: [AXFrame],
        viewport: CGSize,
        context: String
    ) {
        func frame(identifier: String) -> CGRect? {
            frames.first { $0.identifier == identifier }?.frame
        }
        func frame(labelContaining needle: String) -> CGRect? {
            frames.first { $0.label.contains(needle) }?.frame
        }
        guard let eyebrow = frame(identifier: "eyebrowText"),
              let hero = frame(identifier: "logoText"),
              let tagline = frame(identifier: "subtitleText"),
              let pill = frame(identifier: "startButton"),
              let clear = frame(labelContaining: "Clear database (debug)") else {
            let dump = frames.map { "\($0.identifier)|\($0.label)|\($0.frame)" }
            Issue.record("\(context): start-screen elements missing; got \(dump)")
            return
        }

        // Viewport containment (1pt tolerance): frames inside 0,0,viewport.
        let bounds = CGRect(origin: .zero, size: viewport)
        for (name, elementFrame) in [
            ("eyebrow", eyebrow),
            ("hero", hero),
            ("tagline", tagline),
            ("pill", pill),
            ("clear", clear)
        ] {
            #expect(
                bounds.contains(elementFrame),
                "\(context): \(name) frame \(elementFrame) escapes viewport \(bounds)"
            )
        }

        // Order + no overlap (AX frames are top-left origin on iOS).
        let ordered = [eyebrow, hero, tagline, pill, clear]
        for index in ordered.indices.dropFirst() {
            let previous = ordered[index - 1]
            let current = ordered[index]
            #expect(
                previous.maxY <= current.minY + 1,
                "\(context): elements overlap at index \(index): \(previous) vs \(current)"
            )
        }
        #expect(
            pill.width <= viewport.width && pill.width >= 290,
            "\(context): Start pill must fit at 300pt inside the column; got \(pill.width)pt"
        )
        #expect(
            clear.height >= 44,
            "\(context): debug clear must keep its 44pt reachable target; got \(clear.height)pt"
        )
    }
#endif
}
