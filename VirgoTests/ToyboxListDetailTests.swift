// VirgoTests/ToyboxListDetailTests.swift
import SwiftUI
import Testing
@testable import Virgo

/// One boundary-width probe row for both `showsDetail` flags.
private struct ModeCase {
    let width: CGFloat
    let withoutDetail: ToyboxListDetailMode
    let withDetail: ToyboxListDetailMode
}

@Suite("Toybox list & detail family")
struct ToyboxListDetailTests {
    // MARK: - Mode decisions (pure, all platforms)

    @Test("mode decisions at exact boundary widths for both detail flags")
    func modeDecisionsAtBoundaries() {
        let cases = [
            ModeCase(width: 520, withoutDetail: .list, withDetail: .detail),
            ModeCase(width: 799, withoutDetail: .list, withDetail: .detail),
            ModeCase(width: 800, withoutDetail: .split, withDetail: .split),
            ModeCase(width: 1280, withoutDetail: .split, withDetail: .split)
        ]
        for entry in cases {
            #expect(
                ToyboxListDetailMode.mode(width: entry.width, showsDetail: false) == entry.withoutDetail,
                "width \(entry.width) with showsDetail=false must be \(entry.withoutDetail)"
            )
            #expect(
                ToyboxListDetailMode.mode(width: entry.width, showsDetail: true) == entry.withDetail,
                "width \(entry.width) with showsDetail=true must be \(entry.withDetail)"
            )
        }
    }

    // MARK: - Production activation/Back seam (pure, all platforms)

    /// The transition functions are THE production seam — the frame calls
    /// exactly these; this test drives them directly, never a re-implemented
    /// copy of the rules.
    @Test("activation opens detail on every tap; Back preserves selection across resizes")
    func activationAndBackSeam() {
        var selection: String? = "A"
        var showsDetail = false

        func mode(_ width: CGFloat) -> ToyboxListDetailMode {
            ToyboxListDetailMode.mode(width: width, showsDetail: showsDetail)
        }

        // 1. An initial caller selection alone never pushes the detail.
        #expect(mode(520) == .list)

        // 2. Activating "A" opens the detail even though selection was "A".
        ToyboxListDetailTransition.activate("A", selection: &selection, showsDetail: &showsDetail)
        #expect(selection == "A")
        #expect(showsDetail == true)
        #expect(mode(520) == .detail)

        // 3. Back clears the presentation ONLY — selection "A" survives.
        ToyboxListDetailTransition.goBack(showsDetail: &showsDetail)
        #expect(showsDetail == false)
        #expect(selection == "A")
        #expect(mode(520) == .list)

        // 4. Re-activating the SAME selection re-opens the detail.
        ToyboxListDetailTransition.activate("A", selection: &selection, showsDetail: &showsDetail)
        #expect(selection == "A")
        #expect(showsDetail == true)
        #expect(mode(520) == .detail)

        // 5. Activating "B" updates the selection and keeps the detail open.
        ToyboxListDetailTransition.activate("B", selection: &selection, showsDetail: &showsDetail)
        #expect(selection == "B")
        #expect(showsDetail == true)
        #expect(mode(520) == .detail)

        // 6. Widening splits preserving "B" + open detail; narrowing returns
        //    to the detail for "B" — resize resets nothing.
        #expect(mode(1280) == .split)
        #expect(selection == "B")
        #expect(showsDetail == true)
        #expect(mode(520) == .detail)

        // 7. Back, widen, narrow again: split, then list until re-activated.
        ToyboxListDetailTransition.goBack(showsDetail: &showsDetail)
        #expect(mode(1280) == .split)
        #expect(selection == "B")
        #expect(mode(520) == .list)
    }

#if os(macOS)
    // MARK: - Hosted activation + Back seam (real mounted frame)

    /// 520×832 / 1280×832 canvas wrapping the frame with the two rows "A"/"B".
    /// Fresh mounts recreate each presentation state (`initialShowsDetail`)
    /// while the caller-owned selection binding persists in `box` — exactly
    /// the split of ownership production uses.
    @MainActor
    private func seamCanvas(
        selection: Binding<String?>,
        initialShowsDetail: Bool,
        size: CGSize
    ) -> some View {
        ToyboxListDetailFrame(
            selection: selection,
            backLabel: "Back to all songs",
            initialShowsDetail: initialShowsDetail,
            list: { select in
                VStack(spacing: 10) {
                    ToyboxSelectableRow(
                        title: "A",
                        isSelected: selection.wrappedValue == "A",
                        onActivate: { select("A") }
                    )
                    ToyboxSelectableRow(
                        title: "B",
                        isSelected: selection.wrappedValue == "B",
                        onActivate: { select("B") }
                    )
                }
            },
            detail: { title in
                Text("\(title) detail")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(title) detail")
            },
            emptyDetail: {
                Text("Pick a song")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Pick a song")
            }
        )
        .frame(width: size.width, height: size.height)
        .toyboxSurface()
    }

    @MainActor
    @Test("hosted frame: tapping selected row opens detail, Back returns, re-activation and B work")
    func hostedActivationAndBackSeam() {
        final class SeamState {
            var selection: String? = "A"
        }
        let box = SeamState()
        let viewport = CGSize(width: 520, height: 832)
        func canvas(showsDetail: Bool) -> some View {
            seamCanvas(
                selection: Binding(get: { box.selection }, set: { box.selection = $0 }),
                initialShowsDetail: showsDetail,
                size: viewport
            )
        }

        // Starts on the list: the initial caller selection alone never pushes.
        let listDump = hostedAccessibilityLabels(of: canvas(showsDetail: false), viewport: viewport)
        #expect(listDump.labels.contains("A") && listDump.labels.contains("B"), "rows missing: \(listDump.labels)")
        #expect(!listDump.labels.contains("Back to all songs"), "back header must not exist in list state")
        #expect(!listDump.labels.contains("A detail"), "detail must not show before activation")

        // Pressing the ALREADY-SELECTED row "A" opens the detail.
        let pressA = hostedPerformPress(of: canvas(showsDetail: false), viewport: viewport, targetLabel: "A")
        #expect(pressA.found, "no pressable row labeled “A”")
        #expect(pressA.accepted, "press on row “A” was not accepted")
        #expect(box.selection == "A")
        let detailDump = hostedAccessibilityLabels(of: canvas(showsDetail: true), viewport: viewport)
        #expect(detailDump.labels.contains("Back to all songs"), "back button missing in detail state")
        #expect(detailDump.labels.contains("A detail"), "detail content missing; tree: \(detailDump.labels)")
        #expect(!detailDump.labels.contains("B"), "list rows must not coexist with narrow detail")

        // Back returns to the list while selection "A" survives.
        let pressBack = hostedPerformPress(
            of: canvas(showsDetail: true),
            viewport: viewport,
            targetLabel: "Back to all songs"
        )
        #expect(pressBack.found && pressBack.accepted, "back button press failed")
        #expect(box.selection == "A", "Back must never clear the selection")
        let listAgain = hostedAccessibilityLabels(of: canvas(showsDetail: false), viewport: viewport)
        #expect(listAgain.labels.contains("A") && listAgain.labels.contains("B"), "list did not return after Back")

        // Re-activating "A" re-opens; Back again; "B" then updates selection + detail.
        let pressA2 = hostedPerformPress(of: canvas(showsDetail: false), viewport: viewport, targetLabel: "A")
        #expect(pressA2.found && pressA2.accepted)
        let pressBack2 = hostedPerformPress(
            of: canvas(showsDetail: true),
            viewport: viewport,
            targetLabel: "Back to all songs"
        )
        #expect(pressBack2.found && pressBack2.accepted)
        let pressB = hostedPerformPress(of: canvas(showsDetail: false), viewport: viewport, targetLabel: "B")
        #expect(pressB.found && pressB.accepted, "press on row “B” failed")
        #expect(box.selection == "B", "activating B must update the selection")
        let detailB = hostedAccessibilityLabels(of: canvas(showsDetail: true), viewport: viewport)
        #expect(detailB.labels.contains("B detail"), "detail missing; tree: \(detailB.labels)")
    }

    // MARK: - Hosted accessibility labels (list / split / narrow detail)

    @MainActor
    @Test("hosted accessibility exposes rows in list and split states, Back only in narrow detail")
    func hostedAccessibilityExposesRowAndBackLabels() {
        let narrow = CGSize(width: 520, height: 832)
        let wide = CGSize(width: 1280, height: 832)

        let list = hostedAccessibilityLabels(
            of: seamCanvas(selection: .constant("A"), initialShowsDetail: false, size: narrow),
            viewport: narrow
        )
        #expect(list.labels.contains("A") && list.labels.contains("B"), "list rows missing: \(list.labels)")

        let split = hostedAccessibilityLabels(
            of: seamCanvas(selection: .constant("A"), initialShowsDetail: false, size: wide),
            viewport: wide
        )
        #expect(split.labels.contains("A") && split.labels.contains("B"), "split list column rows missing")
        #expect(!split.labels.contains("Back to all songs"), "split state must have no back header")

        let detail = hostedAccessibilityLabels(
            of: seamCanvas(selection: .constant("A"), initialShowsDetail: true, size: narrow),
            viewport: narrow
        )
        #expect(detail.labels.contains("Back to all songs"), "narrow detail must expose the back button label")
        #expect(detail.labels.contains("A detail"), "narrow detail content missing; tree: \(detail.labels)")
    }

#if DEBUG
    // MARK: - Hosted renders from the shared gallery fixture (DEBUG gallery)

    @MainActor
    @Test("split, narrow list and narrow detail render light/dark PNGs with clean borders")
    func listDetailRendersLightAndDarkWithPNGArtifacts() throws {
        let directory = Self.artifactDirectory()
        let wide = CGSize(width: 1280, height: 832)
        let narrow = CGSize(width: 520, height: 832)

        let wideCheck = try Self.renderCheck(
            initialShowsDetail: false,
            size: wide,
            label: "wide",
            basename: "list-detail-wide",
            directory: directory
        )
        let listCheck = try Self.renderCheck(
            initialShowsDetail: false,
            size: narrow,
            label: "narrow list",
            basename: "list-detail-narrow-list",
            directory: directory
        )
        let detailCheck = try Self.renderCheck(
            initialShowsDetail: true,
            size: narrow,
            label: "narrow detail",
            basename: "list-detail-narrow-detail",
            directory: directory
        )

        for check in [wideCheck, listCheck, detailCheck] {
            try Self.verifyPair(check)
        }
        #expect(
            differingPixelFraction(listCheck.light, detailCheck.light) > 0.02,
            "narrow list and narrow detail renders must differ"
        )
    }
#endif // DEBUG
#endif // os(macOS)
}

#if os(macOS)
// MARK: - Shared file-private helpers (same shape as the other Toybox suites)

private func channelDelta(_ a: RasterPixel, _ b: RasterPixel) -> Int {
    abs(Int(a.red) - Int(b.red))
        + abs(Int(a.green) - Int(b.green))
        + abs(Int(a.blue) - Int(b.blue))
}

private func differingPixelFraction(_ a: RasterBitmap, _ b: RasterBitmap) -> Double {
    guard a.pixelCount == b.pixelCount, a.pixelCount > 0 else { return 1 }
    let differing = (0..<a.pixelCount).filter { channelDelta(a.pixel(at: $0), b.pixel(at: $0)) > 24 }.count
    return Double(differing) / Double(a.pixelCount)
}

/// One state's Light + Dark hosted renders with their canvas and PNG targets.
private struct RenderPair {
    let light: RasterBitmap
    let dark: RasterBitmap
    let size: CGSize
    let label: String
    let lightURL: URL
    let darkURL: URL
}

private extension ToyboxListDetailTests {
    /// Renders the shared gallery fixture in one state at `size` in both
    /// color schemes, writing the labeled PNGs (e.g. `list-detail-wide-light.png`).
    @MainActor
    static func renderCheck(
        initialShowsDetail: Bool,
        size: CGSize,
        label: String,
        basename: String,
        directory: URL
    ) throws -> RenderPair {
        func fixture(_ colorScheme: ColorScheme, outputURL: URL) throws -> RasterBitmap {
            try rasterizeHostedView(
                ToyboxListDetailGalleryFixture.frame(
                    selection: .constant("Thunder Beat"),
                    initialShowsDetail: initialShowsDetail
                )
                .padding(24)
                .frame(width: size.width, height: size.height)
                .toyboxSurface(),
                size: size,
                colorScheme: colorScheme,
                outputURL: outputURL
            )
        }
        return RenderPair(
            light: try fixture(.light, outputURL: directory.appendingPathComponent("\(basename)-light.png")),
            dark: try fixture(.dark, outputURL: directory.appendingPathComponent("\(basename)-dark.png")),
            size: size,
            label: label,
            lightURL: directory.appendingPathComponent("\(basename)-light.png"),
            darkURL: directory.appendingPathComponent("\(basename)-dark.png")
        )
    }

    /// Border clearance, nonzero ink, existing PNGs, and Light != Dark.
    private static func verifyPair(_ check: RenderPair) throws {
        for pair in [(bitmap: check.light, url: check.lightURL, scheme: "light"),
                     (bitmap: check.dark, url: check.darkURL, scheme: "dark")] {
            let ground = pair.bitmap.pixel(at: 0)
            #expect(
                borderPixels(of: pair.bitmap).allSatisfy { channelDelta($0, ground) <= 12 },
                "\(check.label) \(pair.scheme) content clipped at a canvas edge"
            )
            let minimumInk = Int(Double(check.size.width * check.size.height) / 50)
            let ink = pair.bitmap.count { channelDelta($0, ground) > 12 }
            #expect(ink > minimumInk, "\(check.label) \(pair.scheme) render has no ink")
            let data = try #require(try? Data(contentsOf: pair.url), "missing PNG at \(pair.url.path)")
            #expect(data.count > 8, "PNG at \(pair.url.path) is empty")
        }
        #expect(
            differingPixelFraction(check.light, check.dark) > 0.05,
            "\(check.label) light and dark renders must differ"
        )
    }

    /// The four 1px canvas border edges: top and bottom rows, left and right columns.
    static func borderPixels(of bitmap: RasterBitmap) -> [RasterPixel] {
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
    static func artifactDirectory() -> URL {
        if let custom = ProcessInfo.processInfo.environment["TOYBOX_ARTIFACT_DIR"], !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("toybox-artifacts", isDirectory: true)
    }
}
#endif
