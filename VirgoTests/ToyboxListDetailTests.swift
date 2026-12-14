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

    /// 520×832 / 1280×832 canvas wrapping the frame with the two rows "A"/"B"
    /// for the hosted accessibility-label probes below.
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
    @Test("hosted frame: ONE live mount — activation, Back, re-activation, B, live resize")
    func hostedActivationAndBackSeam() {
        let state = HostedSeamState()
        let narrow = CGSize(width: 520, height: 832)
        let wide = CGSize(width: 1280, height: 832)
        let session = HostedAccessibilitySession(of: HostedTestHarness(state: state), viewport: narrow)
        defer { session.close() }

        // 1. Initial mount: list rows only — no Back, no detail.
        Self.assertList(on: session, context: "initial mount")
        #expect(!session.labels().labels.contains("Detail: Alpha"), "detail must not show before activation")

        // 2. Pressing the ALREADY-SELECTED row "Alpha" opens the detail on
        //    the SAME live host.
        let pressA = session.press(targetLabel: "Alpha")
        #expect(pressA.found && pressA.accepted, "press on row “Alpha” failed")
        #expect(state.selection == "A")
        Self.assertDetail(on: session, expected: "Detail: Alpha", context: "after Alpha press")
        #expect(!session.labels().labels.contains("Beta"), "rows must not coexist with narrow detail")

        // 3. Back returns to the list while selection "A" survives.
        Self.pressBack(on: session, expectSelection: "A", state: state, context: "after Back")
        Self.assertList(on: session, context: "after Back")

        // 4. Re-activating "Alpha" re-opens the detail.
        let pressA2 = session.press(targetLabel: "Alpha")
        #expect(pressA2.found && pressA2.accepted, "re-press on “Alpha” failed")
        Self.assertDetail(on: session, expected: "Detail: Alpha", context: "after re-activation")

        // 5. Back again, then "Beta": selection updates to "B", detail too.
        Self.pressBack(on: session, expectSelection: "A", state: state, context: "before Beta")
        let pressBeta = session.press(targetLabel: "Beta")
        #expect(pressBeta.found && pressBeta.accepted, "press on row “Beta” failed")
        #expect(state.selection == "B", "activating Beta must update the selection")
        Self.assertDetail(on: session, expected: "Detail: Beta", context: "after Beta press")

        // 6. Live resize of the SAME host to 1280×832: split shows the list
        //    rows AND "Detail: Beta" simultaneously — nothing resets.
        session.resize(to: wide)
        let split = session.labels().labels
        #expect(split.contains("Alpha") && split.contains("Beta"), "split rows missing; tree: \(split)")
        #expect(split.contains("Detail: Beta"), "split detail column missing; tree: \(split)")
        #expect(!split.contains("Back to all songs"), "split state must have no back header")

        // 7. Resize back to 520×832: narrow detail for "B" with Back remains.
        session.resize(to: narrow)
        Self.assertDetail(on: session, expected: "Detail: Beta", context: "after narrowing back")
        #expect(!session.labels().labels.contains("Beta"), "rows must not coexist with narrow detail after resize")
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

    // MARK: - Selectable row slab treatment (RenderRasterProbe is AppKit-backed)

    @MainActor
    @Test("pressing a selected row consumes the shadow; unselected tints — zero reflow")
    func selectableRowPressChangesPixelsWithoutReflow() throws {
        // Selected rows carry the 4pt shadow: pressing shifts into the shadow
        // footprint. Unselected rows are flat: pressing tints neutralChip.
        for selected in [true, false] {
            let resting = try ToyboxSelectableRowPressProbe.render(selected: selected, pressed: false)
            let pressed = try ToyboxSelectableRowPressProbe.render(selected: selected, pressed: true)

            // The mint marker trails the row (WIDTH reflow moves it) and the
            // sky marker hangs under it (HEIGHT reflow moves it): pressing
            // must change row pixels WITHOUT moving either sibling.
            let probe = ToyboxSelectableRowPressProbe.self
            let restingMint = try #require(
                probe.markerBounds(of: resting, matching: probe.isMarkerMint),
                "selected=\(selected): mint marker not found in resting render"
            )
            let restingSky = try #require(
                probe.markerBounds(of: resting, matching: probe.isMarkerSky),
                "selected=\(selected): sky marker not found in resting render"
            )
            let rowColumns = 0..<Int(restingMint.minX)
            #expect(
                probe.differingFraction(pressed, resting, columns: rowColumns) > 0.005,
                "selected=\(selected): pressed row must change rendered pixels"
            )
            for (marker, restingRect, name) in [
                (probe.isMarkerMint, restingMint, "mint"),
                (probe.isMarkerSky, restingSky, "sky")
            ] {
                let rect = try #require(
                    probe.markerBounds(of: pressed, matching: marker),
                    "selected=\(selected): \(name) marker missing in pressed render"
                )
                #expect(rect == restingRect, "selected=\(selected): \(name) marker moved — parent reflowed")
                #expect(
                    probe.regionIdentical(pressed, resting, region: restingRect),
                    "selected=\(selected): \(name) marker pixels changed — parent reflowed"
                )
            }
        }
    }

    @MainActor
    @Test("row with the 48pt leading ring measures exactly 68pt tall")
    func rowHeightIsExactly68() {
        let host = NSHostingView(
            rootView: ToyboxSelectableRow(
                title: "Thunder Beat",
                subtitle: "Rock Masters",
                isSelected: false,
                onActivate: {},
                leading: { ToyboxDrumRing(bpm: 140, tint: .tomato, size: .row) },
                trailing: { EmptyView() }
            )
        )
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.height == 68, "row measured \(host.fittingSize.height)pt, expected 68pt")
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

    @MainActor
    @Test("settings split at 1280×832 renders light/dark PNGs with rows and detail")
    func settingsListDetailRendersLightAndDarkWithPNGArtifacts() throws {
        let directory = Self.artifactDirectory()
        // Wide split mode: the 320pt Settings list column (candy squares,
        // selected row, chevrons) beside the detail card, per the mockup.
        let size = CGSize(width: 1280, height: 832)
        let check = try Self.renderCheck(
            variant: .settings,
            initialShowsDetail: true,
            size: size,
            label: "settings wide split",
            basename: "list-detail-settings",
            directory: directory
        )
        try Self.verifyPair(check)

        // The same Settings split render must surface the list rows in the
        // hosted accessibility tree (row labels combine title + subtitle).
        let dump = hostedAccessibilityLabels(
            of: ToyboxListDetailGalleryFixture.settingsFrame(
                selection: .constant("Input"),
                initialShowsDetail: true
            )
            .padding(24)
            .frame(width: size.width, height: size.height)
            .toyboxSurface(),
            viewport: size
        )
        for row in ["Input", "Drum notation", "Appearance"] {
            #expect(
                dump.labels.contains { $0.hasPrefix(row) },
                "settings row “\(row)” missing; tree: \(dump.labels)"
            )
        }
    }

    @MainActor
    @Test("Scores fixture rows expose the trailing best score in their accessibility label")
    func scoresFixtureRowLabelsIncludeScore() {
        let narrow = CGSize(width: 520, height: 832)
        let dump = hostedAccessibilityLabels(
            of: ToyboxListDetailGalleryFixture.frame(selection: .constant(nil))
                .padding(24)
                .frame(width: narrow.width, height: narrow.height)
                .toyboxSurface(),
            viewport: narrow
        )
        #expect(
            dump.labels.contains { $0.contains("Thunder Beat") && $0.contains("128,450") },
            "Scores row label must include the visible best score; tree: \(dump.labels)"
        )
    }
#endif // DEBUG
#endif // os(macOS)
}

#if os(macOS)
// MARK: - Single-mount live-host seam harness (production types only)

/// Reference box reporting the caller-owned selection out of the harness —
/// production callers own `selection` exactly this way.
private final class HostedSeamState {
    var selection: String? = "A"
}

/// Minimal `@State`-owning harness around ONE `ToyboxListDetailFrame` so
/// SwiftUI actually updates its `@State` and re-renders live inside the
/// single `NSHostingView` across every transition and resize.
private struct HostedTestHarness: View {
    @State private var selection: String? = "A"
    let state: HostedSeamState

    /// Selection id → row display title, mirroring production's song lookup.
    fileprivate static func displayTitle(for selection: String) -> String {
        selection == "A" ? "Alpha" : "Beta"
    }

    var body: some View {
        ToyboxListDetailFrame(
            selection: Binding(
                get: { selection },
                set: { selection = $0; state.selection = $0 }
            ),
            backLabel: "Back to all songs",
            initialShowsDetail: false,
            list: { select in
                VStack(spacing: 10) {
                    ToyboxSelectableRow(
                        title: "Alpha",
                        isSelected: selection == "A",
                        onActivate: { select("A") }
                    )
                    ToyboxSelectableRow(
                        title: "Beta",
                        isSelected: selection == "B",
                        onActivate: { select("B") }
                    )
                }
            },
            detail: { selected in
                Text("Detail: \(Self.displayTitle(for: selected))")
                    .font(ToyboxType.rubik(24, weight: .black))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Detail: \(Self.displayTitle(for: selected))")
            },
            emptyDetail: {
                Text("Pick a song")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Pick a song")
            }
        )
        .toyboxSurface()
    }
}

private extension ToyboxListDetailTests {
    /// Presses the back button on the live host and pins the preserved selection.
    @MainActor
    static func pressBack(
        on session: HostedAccessibilitySession,
        expectSelection: String,
        state: HostedSeamState,
        context: String
    ) {
        let press = session.press(targetLabel: "Back to all songs")
        #expect(press.found && press.accepted, "\(context): back press failed")
        #expect(state.selection == expectSelection, "\(context): Back must never clear the selection")
    }

    /// The live host shows both list rows, no back header and no detail.
    @MainActor
    static func assertList(on session: HostedAccessibilitySession, context: String) {
        let tree = session.labels().labels
        #expect(tree.contains("Alpha") && tree.contains("Beta"), "\(context): rows missing: \(tree)")
        #expect(!tree.contains("Back to all songs"), "\(context): back header must not exist in list state")
        #expect(!tree.contains("Detail: Alpha") && !tree.contains("Detail: Beta"), "\(context): detail leaked: \(tree)")
    }

    /// The live host shows `expected` detail content with the back header.
    @MainActor
    static func assertDetail(
        on session: HostedAccessibilitySession,
        expected: String,
        context: String
    ) {
        let tree = session.labels().labels
        #expect(tree.contains(expected), "\(context): \(expected) missing; tree: \(tree)")
        #expect(tree.contains("Back to all songs"), "\(context): back button missing")
    }
}
#endif

#if os(macOS) && DEBUG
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

/// Which shared gallery fixture the check renders.
private enum FixtureVariant {
    case songs
    case settings
}

private extension ToyboxListDetailTests {
    /// Renders the shared gallery fixture in one state at `size` in both
    /// color schemes, writing the labeled PNGs (e.g. `list-detail-wide-light.png`).
    @MainActor
    static func renderCheck(
        variant: FixtureVariant = .songs,
        initialShowsDetail: Bool,
        size: CGSize,
        label: String,
        basename: String,
        directory: URL
    ) throws -> RenderPair {
        func fixture(_ colorScheme: ColorScheme, outputURL: URL) throws -> RasterBitmap {
            let frame: AnyView = variant == .settings
                ? AnyView(
                    ToyboxListDetailGalleryFixture.settingsFrame(
                        selection: .constant("Input"),
                        initialShowsDetail: initialShowsDetail
                    )
                )
                : AnyView(
                    ToyboxListDetailGalleryFixture.frame(
                        selection: .constant("Thunder Beat"),
                        initialShowsDetail: initialShowsDetail
                    )
                )
            return try rasterizeHostedView(
                frame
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
