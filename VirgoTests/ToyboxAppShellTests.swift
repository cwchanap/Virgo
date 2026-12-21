// VirgoTests/ToyboxAppShellTests.swift
import SwiftUI
import Testing
@testable import Virgo

@Suite("Toybox app shell")
struct ToyboxAppShellTests {
    // MARK: - Destination derivations (pure, all platforms)

    @Test("destinations derive dock IDs and Cmd digits from case order")
    func destinationDerivations() {
        #expect(AppDestination.allCases.map(\.rawValue) == ["songs", "metronome", "scores", "settings"])
        #expect(AppDestination.allCases.first == .songs, "shell default selection is Songs")
        for destination in AppDestination.allCases {
            #expect(destination.accessibilityIdentifier == "dock." + destination.rawValue)
            #expect(destination.shortcutDigit == AppDestination.allCases.firstIndex(of: destination)! + 1)
        }
        #expect(AppDestination.songs.accessibilityIdentifier == "dock.songs")
        #expect(AppDestination.settings.shortcutDigit == 4)
    }

    @Test("dock metrics match the reference board and the icon row fits 320pt")
    func dockMetrics() {
        #expect(ToyboxMetrics.dockCornerRadius == 36)
        #expect(ToyboxMetrics.dockButtonHeight == 52)
        #expect(ToyboxMetrics.dockButtonRadius == ToyboxMetrics.dockButtonHeight / 2)
        #expect(ToyboxMetrics.dockPadding == 8, "3pt outline + 5pt breathing = 8 from the edge")
        #expect(ToyboxMetrics.dockBottomOffset == 20)
        #expect(ToyboxMetrics.dockIconTileSize == 34)
        #expect(ToyboxMetrics.dockIconSize == 21)
        #expect(ToyboxMetrics.dockLabelLeadingPadding == 9)
        #expect(ToyboxMetrics.dockLabelTrailingPadding == 18)
        let iconRowTotal = 4 * ToyboxMetrics.dockIconButtonWidth
            + 3 * ToyboxMetrics.dockGap
            + 2 * ToyboxMetrics.dockPadding
        #expect(iconRowTotal == 284)
        #expect(iconRowTotal <= 320, "icon row must fit a 320pt split")
        #expect(ToyboxMetrics.dockIconTileSize <= ToyboxMetrics.dockIconButtonWidth)
        #expect(ToyboxMetrics.dockIconTileSize <= ToyboxMetrics.dockButtonHeight)
    }

#if os(macOS)
    // MARK: - Hosted shell seam (real ToyboxAppShell, stand-in destinations)

    @MainActor
    @Test("hosted shell: dock presses expose only the active slot; visits mount once; child state survives")
    func hostedDockFlowRetainsDestinations() {
        let state = ShellStandInState()
        let session = HostedAccessibilitySession(
            of: ShellTestHarness(state: state, showsScrollList: false),
            viewport: CGSize(width: 1280, height: 832)
        )
        defer { session.close() }

        // Initial mount builds Songs only — Metronome is never eager.
        Self.assertOnlyContent(on: session, active: .songs, context: "initial mount")
        #expect(state.appearCounts[.songs] == 1)
        #expect(state.appearCounts[.metronome] == nil, "Metronome must not be built before first visit")
        #expect(state.activeByDestination[.songs] == true)
        #expect(state.enabledByDestination[.songs] == true)

        Self.mutateSongsChildState(on: session)
        Self.pressDock(on: session, .songs, context: "reselect Songs")
        Self.assertSongsChildStateRetained(on: session, state: state, context: "after reselect")

        Self.pressDock(on: session, .metronome, context: "Songs→Metronome")
        #expect(
            !session.labels().labels.contains("Songs pushed detail"),
            "pushed route must be hidden (not popped) while Songs is inactive"
        )
        #expect(state.appearCounts[.metronome] == 1)
        #expect(state.activeByDestination[.songs] == false, "hidden slot must report inactive")
        #expect(state.activeByDestination[.metronome] == true)
        #expect(state.enabledByDestination[.songs] == false, "hidden slot must report disabled")
        #expect(state.enabledByDestination[.metronome] == true)

        Self.pressDock(on: session, .scores, context: "Metronome→Scores")
        #expect(state.appearCounts[.scores] == 1)
        Self.pressDock(on: session, .settings, context: "Scores→Settings")
        #expect(state.appearCounts[.settings] == 1)

        Self.pressDock(on: session, .songs, context: "Settings→Songs")
        Self.assertSongsChildStateRetained(on: session, state: state, context: "after Settings→Songs")
        #expect(state.enabledByDestination[.songs] == true)
        #expect(state.enabledByDestination[.settings] == false, "hidden slot must report disabled")
        for destination in AppDestination.allCases {
            #expect(
                state.appearCounts[destination] == 1,
                "\(destination.title) remounted: appeared \(String(describing: state.appearCounts[destination]))x"
            )
        }
    }

    @MainActor
    @Test("hosted shell: resize 1280→520→320→1280 keeps selection, state and spoken dock labels")
    func hostedResizeKeepsSelectionStateAndLabels() {
        let state = ShellStandInState()
        let session = HostedAccessibilitySession(
            of: ShellTestHarness(state: state, showsScrollList: false),
            viewport: CGSize(width: 1280, height: 832)
        )
        defer { session.close() }

        Self.mutateSongsChildState(on: session)
        Self.pressDock(on: session, .settings, context: "select Settings at 1280")

        session.resize(to: CGSize(width: 520, height: 832))
        Self.assertOnlyContent(on: session, active: .settings, context: "at 520 (icon row)")
        Self.assertDockLabelsSpoken(on: session, context: "at 520")
        Self.pressDock(on: session, .songs, context: "narrow dock press Songs")
        Self.assertSongsChildStateRetained(on: session, state: state, context: "at 520 after Songs")

        session.resize(to: CGSize(width: 320, height: 832))
        Self.assertDockLabelsSpoken(on: session, context: "at 320")

        session.resize(to: CGSize(width: 1280, height: 832))
        Self.assertOnlyContent(on: session, active: .songs, context: "back at 1280")
        Self.assertSongsChildStateRetained(on: session, state: state, context: "back at 1280")
        #expect(state.appearCounts[.songs] == 1, "resize must not remount the destination")
    }

    @MainActor
    @Test("hosted shell: Songs scroll offset survives switches; last row clears the dock when scrolled to bottom")
    func hostedScrollAnchorAndFinalRowClearance() throws {
        let state = ShellStandInState()
        let session = HostedAccessibilitySession(
            of: ShellTestHarness(state: state, showsScrollList: true),
            viewport: CGSize(width: 1280, height: 832)
        )
        defer { session.close() }

        // Row pitch/inset are width-independent in this fixed-height fixture,
        // so measure them once at the initially realized top before driving
        // the retained-scroll path. Direct AppKit scrolls do not reliably
        // re-realize lazy rows inside the nested host; the bottom proof below
        // is geometric instead.
        let rowGeometry = try Self.measureTopRowGeometry(on: session, context: "1280×832 top")
        let requestedOffset: CGFloat = 400
        let landed = session.scrollTo(y: requestedOffset)
        #expect(
            abs((landed ?? 0) - requestedOffset) < 1,
            "scroll setup missed \(requestedOffset): \(String(describing: landed))"
        )

        Self.pressDock(on: session, .metronome, context: "leave Songs")
        Self.pressDock(on: session, .songs, context: "return to Songs")
        let retained = session.scrollOffset()
        #expect(abs((retained ?? 0) - requestedOffset) < 1, "Songs scroll anchor lost: \(String(describing: retained))")

        // Short window: scroll fully to the bottom and probe geometry
        // against the dock CARD's top edge (not a button's — the button
        // top sits dockPadding below the card top, so a row could
        // overlap the card and still clear the button).
        session.resize(to: CGSize(width: 520, height: 480))
        try Self.assertFinalRowClearsDockCard(
            on: session,
            rowGeometry: rowGeometry,
            context: "short window 520×480"
        )
    }

    @MainActor
    // NOTE: macOS @ScaledMetric ignores the dynamicTypeSize override in
    // test hosts (Task 1 finding), so this case exercises the env path
    // only — genuine AX3 growth is verified on iOS/CI, not claimed here.
    @Test("hosted shell: final row clears the dock card at accessibility text size in a short window")
    func hostedFinalRowClearsDockCardAtLargeText() throws {
        let state = ShellStandInState()
        let session = HostedAccessibilitySession(
            of: ShellTestHarness(state: state, showsScrollList: true)
                .environment(\.dynamicTypeSize, .accessibility3),
            viewport: CGSize(width: 520, height: 480)
        )
        defer { session.close() }

        let rowGeometry = try Self.measureTopRowGeometry(on: session, context: "accessibility3 top")
        try Self.assertFinalRowClearsDockCard(
            on: session,
            rowGeometry: rowGeometry,
            context: "accessibility3 520×480"
        )
    }

    /// Regression (final review P1-1): a VISITED destination whose minimum
    /// layout (1200pt fixed stack, mirroring the tall non-scrolling
    /// Metronome) exceeds a short window must not enlarge the retained
    /// shell after switching away — the previous maximum-only frame let
    /// the hidden oversized slot dictate the ZStack size, displacing the
    /// dock below the window. Asserts the ENTIRE dock card and the active
    /// Songs viewport stay inside the hosting window at 520×480.
    @MainActor
    @Test("hosted shell: visited oversized Metronome does not enlarge shell at 520×480 after returning to Songs")
    func hostedOversizedVisitedDestinationDoesNotEnlargeShell() throws {
        let state = ShellStandInState()
        let session = HostedAccessibilitySession(
            of: ShellTestHarness(state: state, showsScrollList: true, metronomeOversized: true),
            viewport: CGSize(width: 1280, height: 832)
        )
        defer { session.close() }

        Self.pressDock(on: session, .metronome, context: "visit oversized Metronome")
        Self.pressDock(on: session, .songs, context: "return to Songs")

        session.resize(to: CGSize(width: 520, height: 480))
        _ = session.labels()
        let frames = session.frames()
        let windowFrame = session.hostingWindowFrame
        #expect(
            abs(windowFrame.width - 520) <= 1 && abs(windowFrame.height - 480) <= 1,
            "hosting window must be 520×480 after resize; got \(windowFrame)"
        )
        let dockCard = try #require(
            frames.first { $0.identifier == "dockCard" },
            "no dockCard frame at 520×480: \(frames.map(\.label))"
        )
        let songsViewport = try #require(
            frames.first { $0.identifier == "songsScrollView" },
            "no Songs viewport frame at 520×480: \(frames.map(\.label))"
        )
        for (name, frame) in [("dock card", dockCard.frame), ("Songs viewport", songsViewport.frame)] {
            #expect(
                frame.minX >= windowFrame.minX - 1 && frame.maxX <= windowFrame.maxX + 1
                    && frame.minY >= windowFrame.minY - 1 && frame.maxY <= windowFrame.maxY + 1,
                "\(name) frame \(frame) escapes hosting window \(windowFrame) at 520×480"
            )
        }
        Self.assertOnlyContent(on: session, active: .songs, context: "520×480 after oversized visit")
    }

    /// The REAL Metronome (the oversized destination above mirrors) must
    /// remain fully reachable when active in a short window: its stack
    /// scrolls and the document bottom (last practice tip) is reachable
    /// at the measured scroll bottom. Mounts MetronomeView directly (its
    /// onAppear configure semantics are unchanged by the ScrollView wrap).
    @MainActor
    @Test("hosted Metronome: tall stack scrolls in a short window")
    func hostedRealMetronomeScrollsInShortWindow() throws {
        let canvas = MetronomeView()
            .environmentObject(MetronomeEngine(audioDriver: RecordingAudioDriver()))
        let session = HostedAccessibilitySession(
            of: canvas,
            viewport: CGSize(width: 520, height: 392)
        )
        defer { session.close() }

        _ = session.labels()
        let geometry = try #require(session.scrollGeometry(), "Metronome must host a scroll view")
        #expect(
            geometry.contentHeight > geometry.viewportHeight,
            "Metronome content must exceed the short viewport and scroll"
        )
        let maxOffset = geometry.contentHeight - geometry.viewportHeight
        _ = session.scrollTo(y: maxOffset)
        _ = session.labels()
        let settled = try #require(session.scrollGeometry(), "Metronome scroll geometry lost after scrolling")
        #expect(
            abs(settled.offset - maxOffset) <= 2,
            "Metronome did not settle at measured bottom \(maxOffset): offset \(settled.offset)"
        )
        // Reachability is geometric: at the settled bottom offset the
        // visible span ends at the document bottom (where the last
        // practice tip lives). Plain Text in this scroll document vends
        // no AX label in the hosted walk (measured), so label presence
        // cannot prove it — the measured document span can.
        #expect(
            abs((settled.offset + settled.viewportHeight) - settled.contentHeight) <= 2,
            "visible span at bottom must end at the document bottom"
        )
        #expect(
            settled.contentHeight - settled.viewportHeight > 100,
            "Metronome must have a substantial scroll range in a short window"
        )
    }

    @MainActor
    @Test("hosted shell: retained hidden slot does not swallow active clicks")
    func hostedHiddenSlotDoesNotSwallowActiveClicks() {
        let state = ShellStandInState()
        let session = HostedAccessibilitySession(
            of: ShellTestHarness(state: state, showsScrollList: false),
            viewport: CGSize(width: 1280, height: 832)
        )
        defer { session.close() }

        Self.pressDock(on: session, .settings, context: "mount Settings above Songs")
        Self.pressDock(on: session, .songs, context: "return below retained Settings")
        #expect(state.typeDraftClicks == 0)

        #expect(session.click(targetLabel: "Type draft"), "active Songs click target missing")
        #expect(
            state.typeDraftClicks == 1,
            "retained hidden Settings swallowed the active Songs click"
        )
    }

    @MainActor
    @Test("hosted shell: hidden scroll rows leave the accessibility tree")
    func hostedHiddenScrollRowsLeaveAccessibilityTree() {
        let state = ShellStandInState()
        let session = HostedAccessibilitySession(
            of: ShellTestHarness(state: state, showsScrollList: true),
            viewport: CGSize(width: 1280, height: 832)
        )
        defer { session.close() }

        let activeLabels = session.labels().labels
        #expect(
            activeLabels.contains("Song row 1"),
            "test setup must expose a scrolling Songs row before hiding the destination"
        )
        #expect(
            activeLabels.contains("Songs draft field"),
            "test setup must expose the platform-backed Songs control before hiding the destination"
        )
        Self.pressDock(on: session, .metronome, context: "hide scrolling Songs")

        let labels = session.labels().labels
        #expect(!labels.contains("Song row 1"), "hidden Songs rows must not remain in the AX tree")
        #expect(!labels.contains("Song row 2"), "hidden Songs rows must not remain in the AX tree")
        #expect(
            !labels.contains("Songs draft field"),
            "the hidden platform-backed Songs control must not remain in the AX tree"
        )
    }

    @MainActor
    @Test("hosted shell: destination surface fills the bottom dock inset")
    func hostedDestinationSurfaceFillsDockInset() throws {
        let bitmap = try rasterizeHostedView(
            ToyboxAppShell { _ in
                Color.clear.appSurface()
            },
            size: CGSize(width: 1280, height: 832),
            colorScheme: .light
        )

        let x = 8
        let y = bitmap.height - 2
        let pixel = bitmap.pixel(at: y * bitmap.width + x)
        #expect(
            abs(Int(pixel.red) - 244) <= 6
                && abs(Int(pixel.green) - 239) <= 6
                && abs(Int(pixel.blue) - 228) <= 6
                && pixel.alpha > 200,
            "bottom-left dock inset must be Palette.paper, got \(pixel)"
        )
    }

    @MainActor
    @Test("hosted shell: legacy accent controls use vermillion")
    func hostedShellAppliesVermillionAccentTint() throws {
        let state = ShellStandInState()
        let bitmap = try rasterizeHostedView(
            ShellTestHarness(state: state, showsScrollList: false, showsTintProbe: true),
            size: CGSize(width: 520, height: 480),
            colorScheme: .light
        )

        let vermillionPixels = bitmap.count { pixel in
            pixel.alpha > 200 && pixel.red > 150 && pixel.green < 100 && pixel.blue < 90
        }
        #expect(
            vermillionPixels > 20,
            "bordered-prominent probe must render in Palette.vermillion, not the system accent"
        )
    }

    @MainActor
    @Test("hosted shell: switching away resigns focus held by a child text field")
    func hostedSwitchResignsFocusedChildField() {
        let state = ShellStandInState()
        let session = HostedAccessibilitySession(
            of: ShellTestHarness(state: state, showsScrollList: false),
            viewport: CGSize(width: 1280, height: 832)
        )
        defer { session.close() }

        // Focus setup goes through makeFirstResponder, never a synthetic
        // mouse-down: NSTextView mouse tracking wedges headless CI
        // forever (watchdog-proven), and AX-press does not focus a field.
        // The focus assertions below are unchanged.
        let focusedField = session.focusTextField(labeled: "Songs draft field")
        #expect(focusedField, "could not focus Songs draft field without mouse events")
        Self.waitForSongsFieldFocus(state, on: session, expected: true, context: "after field focus")

        Self.pressDock(on: session, .metronome, context: "switch away from focused field")
        Self.waitForSongsFieldFocus(state, on: session, expected: false, context: "after switch to Metronome")

        Self.pressDock(on: session, .songs, context: "switch back to Songs")
        #expect(state.songsFieldFocused == false, "returning must not refocus the previously focused field")
    }

    @MainActor
    @Test("hosted shell: dock switch does not resign focus in an unrelated window")
    func hostedSwitchLeavesUnrelatedWindowResponderAlone() {
        let state = ShellStandInState()
        let session = HostedAccessibilitySession(
            of: ShellTestHarness(state: state, showsScrollList: false),
            viewport: CGSize(width: 1280, height: 832)
        )
        defer { session.close() }

        // Unrelated borderless window holding its own first responder —
        // the shell must not reach into it when switching destinations.
        let unrelatedField = NSTextField(frame: NSRect(x: 0, y: 0, width: 160, height: 28))
        let unrelatedWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 60),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        unrelatedWindow.contentView = unrelatedField
        unrelatedWindow.orderBack(nil)
        defer { unrelatedWindow.orderOut(nil) }
        #expect(unrelatedWindow.makeFirstResponder(unrelatedField), "unrelated field could not take focus")
        // AppKit installs the field editor (NSTextView) as first responder
        // for a focused text field — capture whoever holds it, not the field.
        let responderBefore = unrelatedWindow.firstResponder
        #expect(responderBefore !== unrelatedWindow, "precondition: unrelated window holds no responder")

        Self.pressDock(on: session, .metronome, context: "switch with unrelated window focused")
        _ = session.labels()
        #expect(
            unrelatedWindow.firstResponder === responderBefore,
            "dock switch resigned a responder in an unrelated window"
        )
    }

    @MainActor
    @Test("hosted dock: tiles paint their destination candy in light and dark, labelled and icon-only")
    func hostedDockTilesUseDestinationCandy() throws {
        for (scheme, schemeLabel) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            for (width, rowLabel) in [(CGFloat(1280), "labelled"), (CGFloat(320), "icon-only")] {
                let bitmap = try rasterizeHostedView(
                    ToyboxAppShell { _ in Color.clear.appSurface() },
                    size: CGSize(width: width, height: 832),
                    colorScheme: scheme
                )
                for destination in AppDestination.allCases {
                    let context = "\(schemeLabel) \(rowLabel) \(destination.title)"
                    let bounds = try #require(
                        candyTileBounds(hex: destination.toyboxCandy.hex, in: bitmap),
                        "\(context): no tile painted in \(destination.toyboxCandy)"
                    )
                    // Antialiased edge pixels sit just outside the ±2 candy
                    // match, so the detected interior runs a few points short.
                    #expect(
                        abs(bounds.width - ToyboxMetrics.dockIconTileSize) <= 4
                            && abs(bounds.height - ToyboxMetrics.dockIconTileSize) <= 4,
                        "\(context): tile bounds \(bounds) not \(ToyboxMetrics.dockIconTileSize)pt square"
                    )
                    // Songs is selected by default, so its tile sits over the
                    // ink pill. 14pt toward the leading edge is 3pt inside the
                    // tile edge, clear of the 21pt glyph and the 11pt corner arc.
                    let x = Int(bounds.midX.rounded()) - 14
                    let y = Int(bounds.midY.rounded())
                    let pixel = bitmap.pixel(at: y * bitmap.width + x)
                    let expected = rasterPixel(hex: destination.toyboxCandy.hex)
                    let hex = String(destination.toyboxCandy.hex, radix: 16)
                    #expect(
                        abs(Int(pixel.red) - Int(expected.red)) <= 2
                            && abs(Int(pixel.green) - Int(expected.green)) <= 2
                            && abs(Int(pixel.blue) - Int(expected.blue)) <= 2
                            && pixel.alpha > 200,
                        "\(context): sample \(pixel) at (\(x), \(y)) is not #\(hex)"
                    )
                }
            }
        }
    }

    @MainActor
    @Test("hosted dock: every button exposes its title as accessibility help in both rows")
    func hostedDockButtonsExposeTitleAsHelp() throws {
        for (width, rowLabel) in [(CGFloat(1280), "labelled"), (CGFloat(320), "icon-only")] {
            let frames = hostedAccessibilityFramesAndWindow(
                of: ToyboxDock(selection: .songs, onSelect: { _ in }),
                viewport: CGSize(width: width, height: 100)
            ).frames
            for destination in AppDestination.allCases {
                let context = "\(rowLabel) \(destination.title)"
                let button = try #require(
                    frames.first { $0.identifier == destination.accessibilityIdentifier },
                    "\(context): missing from frame walk: \(frames.map(\.label))"
                )
                #expect(button.label == destination.title, "\(context): label \(button.label)")
                #expect(button.help == destination.title, "\(context): AXHelp \(button.help ?? "nil")")
            }
        }
    }
#endif
}

#if os(macOS)
// MARK: - Stand-in harness (production shell only; no real destinations)

/// Reference box for stand-in appearance/activation observations.
private final class ShellStandInState {
    var appearCounts: [AppDestination: Int] = [:]
    var activeByDestination: [AppDestination: Bool] = [:]
    var enabledByDestination: [AppDestination: Bool] = [:]
    var songsDraft = "empty"
    var songsPathCount = 0
    var songsFieldFocused = false
    var typeDraftClicks = 0
}

/// One stand-in destination: distinct content label, appearance counter,
/// the Task 2 activation value, and (Songs only) mutable CHILD state —
/// a real NavigationStack path, a draft value and a focused text field —
/// so retention/focus proofs read stand-in-owned state, never
/// shell/content-closure state or a Boolean detail stand-in.
private struct ShellStandInView: View {
    let destination: AppDestination
    let state: ShellStandInState
    let showsScrollList: Bool
    var showsTintProbe: Bool = false
    /// Mirrors the real Metronome's tall non-scrolling stack: a fixed
    /// 1200pt-tall VStack whose minimum layout exceeds short windows.
    var metronomeOversized: Bool = false

    @Environment(\.isDestinationActive) private var isDestinationActive
    @Environment(\.isEnabled) private var isEnabled
    @State private var draft = "empty"
    @State private var path: [String] = []
    @FocusState private var songsFieldFocused: Bool

    var body: some View {
        Group {
            if destination == .songs {
                songsStandIn
            } else if destination == .metronome && metronomeOversized {
                oversizedMetronomeStandIn
            } else {
                Text("\(destination.title) content")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(destination.title) content")
            }
        }
        .onAppear { state.appearCounts[destination, default: 0] += 1 }
        .onChange(of: isDestinationActive, initial: true) { _, active in
            state.activeByDestination[destination] = active
        }
        .onChange(of: isEnabled, initial: true) { _, enabled in
            state.enabledByDestination[destination] = enabled
        }
        .onChange(of: draft) { _, newDraft in
            state.songsDraft = newDraft
        }
        .onChange(of: path) { _, newPath in
            state.songsPathCount = newPath.count
        }
        .onChange(of: songsFieldFocused) { _, focused in
            state.songsFieldFocused = focused
        }
    }

    /// Fixed-height oversized stack (minimum layout 1200pt tall): stands
    /// in for the tall Metronome destination so a maximum-only slot frame
    /// would let it enlarge the shell even while hidden.
    private var oversizedMetronomeStandIn: some View {
        VStack(spacing: 30) {
            Text("Metronome content")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Metronome content")
            Spacer()
            Text("Metronome middle")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Metronome middle")
            Spacer()
            Text("Metronome bottom")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Metronome bottom")
        }
        .frame(height: 1200)
    }

    /// A real stack: the pushed route replaces the root while presented,
    /// so its label surviving a hide/show cycle proves the shell kept the
    /// mounted stack (path included) instead of popping/remounting it.
    private var songsStandIn: some View {
        NavigationStack(path: $path) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Songs content")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Songs content")
                TextField("Songs draft field", text: $draft)
                    .focused($songsFieldFocused)
                    .accessibilityLabel("Songs draft field")
                if showsTintProbe {
                    Button("Tint probe") {}
                        .buttonStyle(.borderedProminent)
                        .accessibilityHidden(true)
                }
                Button("Type draft") {
                    draft = "typed-in-songs"
                    state.typeDraftClicks += 1
                }
                Text("Draft: \(draft)")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Draft: \(draft)")
                Button("Push detail") { path.append("detail") }
                if showsScrollList {
                    ScrollView {
                        scrollRows
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("songsScrollView")
                }
            }
            .navigationDestination(for: String.self) { _ in
                Text("Songs pushed detail")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Songs pushed detail")
            }
        }
    }

    private var scrollRows: some View {
        // Lazy: only rows near the visible rect are realized (and vended
        // to AX), so "Song row 40" appearing in frames proves it became
        // visible after scrolling — with an eager VStack every row is
        // vended regardless of scroll position and proves nothing.
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(1...40, id: \.self) { index in
                Text("Song row \(index)")
                    .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Song row \(index)")
            }
        }
    }
}

private struct ShellTestHarness: View {
    let state: ShellStandInState
    let showsScrollList: Bool
    var showsTintProbe: Bool = false
    var metronomeOversized: Bool = false

    var body: some View {
        ToyboxAppShell { destination in
            ShellStandInView(
                destination: destination,
                state: state,
                showsScrollList: showsScrollList,
                showsTintProbe: showsTintProbe,
                metronomeOversized: metronomeOversized
            )
            .toyboxSurface()
        }
    }
}

private extension ToyboxAppShellTests {
    @MainActor
    static func pressDock(on session: HostedAccessibilitySession, _ destination: AppDestination, context: String) {
        let press = session.press(targetLabel: destination.title)
        #expect(press.found && press.accepted, "\(context): dock press “\(destination.title)” failed")
        assertOnlyContent(on: session, active: destination, context: context)
    }

    @MainActor
    static func assertOnlyContent(on session: HostedAccessibilitySession, active: AppDestination, context: String) {
        let labels = session.labels().labels
        for destination in AppDestination.allCases {
            let contentLabel = "\(destination.title) content"
            if destination == active {
                // A pushed Songs route replaces the stack root in the tree,
                // so either the root label or the pushed label proves Songs.
                let songsExposed = labels.contains(contentLabel) || labels.contains("Songs pushed detail")
                #expect(
                    destination == .songs ? songsExposed : labels.contains(contentLabel),
                    "\(context): active content “\(contentLabel)” missing: \(labels)"
                )
            } else {
                #expect(
                    !labels.contains(contentLabel),
                    "\(context): hidden content “\(contentLabel)” exposed: \(labels)"
                )
                if destination == .songs {
                    #expect(
                        !labels.contains("Songs pushed detail"),
                        "\(context): pushed route exposed while Songs hidden: \(labels)"
                    )
                }
            }
        }
    }

    @MainActor
    static func assertDockLabelsSpoken(on session: HostedAccessibilitySession, context: String) {
        let labels = session.labels().labels
        for destination in AppDestination.allCases {
            #expect(
                labels.contains(destination.title),
                "\(context): dock label “\(destination.title)” not spoken: \(labels)"
            )
        }
    }

    @MainActor
    static func mutateSongsChildState(on session: HostedAccessibilitySession) {
        let draft = session.press(targetLabel: "Type draft")
        #expect(draft.found && draft.accepted, "Type draft press failed")
        let push = session.press(targetLabel: "Push detail")
        #expect(push.found && push.accepted, "Push detail press failed")
    }

    /// Tolerance (pt) for "settled offset is at the measured bottom":
    /// layout/clip synchronization in this host is exact to a point, but
    /// sub-point rounding between the clip view and SwiftUI is allowed.
    private static let bottomOffsetTolerance: CGFloat = 2

    /// Proves final-row clearance at a VALID bottom from geometry alone:
    /// (1) clamped bottom position — valid range from MEASURED AppKit
    /// geometry (`max(0, contentHeight − viewportHeight)`), never a fixed
    /// constant (manual clip scrolls don't clamp in this host); settled
    /// offset must be at that max (± tolerance) and stable;
    /// (2) FULL containment derived from measured DOCUMENT spans — AX
    /// frames for scroll children ignore the clip offset in this host
    /// (row 40 vends at y=12 — its text-centering inset — in every
    /// session regardless of scroll position), so row position is NOT
    /// read from AX at the bottom. The caller measures pitch/top inset at
    /// the initially realized top; the final row's document span is then
    /// `[(count−1)·pitch + inset, +textHeight]`, which must lie inside
    /// the settled visible span `[offset, offset+viewportHeight]`;
    /// (3) card boundary — the viewport ends at/above the dock CARD top
    /// (origin calibrated per walk from the "Songs content" marker), so
    /// a contained row is on-screen above the card.
    @MainActor
    static func assertFinalRowClearsDockCard(
        on session: HostedAccessibilitySession,
        rowGeometry: TopRowGeometry,
        context: String
    ) throws {
        let rowCount = 40 // stand-in fixture rows 1...40 (scrollRows)
        let top = try Self.scrollGeometry(on: session, context: context)
        let maxOffset = max(0, top.contentHeight - top.viewportHeight)
        #expect(maxOffset > 0, "\(context): fixture does not scroll (geometry \(top))")

        let pitch = rowGeometry.pitch
        let topInset = rowGeometry.topInset
        let textHeight = rowGeometry.textHeight
        #expect(
            pitch > 0 && abs(CGFloat(rowCount) * pitch - top.contentHeight) <= bottomOffsetTolerance,
            "\(context): measured pitch \(pitch) × \(rowCount) != content height \(top.contentHeight)"
        )

        _ = session.scrollTo(y: maxOffset)
        _ = session.labels()
        let settled = try Self.scrollGeometry(on: session, context: context)
        _ = session.labels()
        let settledAgain = try Self.scrollGeometry(on: session, context: context)
        #expect(
            abs(settled.offset - maxOffset) <= bottomOffsetTolerance,
            "\(context): settled offset \(settled.offset) not at measured bottom \(maxOffset)"
        )
        #expect(
            abs(settledAgain.offset - settled.offset) <= bottomOffsetTolerance,
            "\(context): bottom never settled (\(settled.offset) vs \(settledAgain.offset))"
        )

        let frames = session.frames()
        let visibleSpan = settled.offset...(settled.offset + settled.viewportHeight)
        let rowSpanTop = CGFloat(rowCount - 1) * pitch + topInset
        let rowSpan = rowSpanTop...(rowSpanTop + textHeight)
        #expect(
            visibleSpan.contains(rowSpan.lowerBound) && visibleSpan.contains(rowSpan.upperBound),
            "\(context): final row document span \(rowSpan) outside visible span \(visibleSpan) at bottom"
        )

        let card = try #require(frames.first { $0.identifier == "dockCard" }, "\(context): no dockCard frame")
        let viewport = try #require(
            frames.first { $0.identifier == "songsScrollView" },
            "\(context): no scroll viewport frame"
        )
        let marker = try #require(
            frames.first { $0.label == "Songs content" },
            "\(context): no Songs content marker"
        )
        let bottomOrigin = marker.frame.minY > card.frame.minY
        let clearsCard = bottomOrigin
            ? viewport.frame.minY >= card.frame.maxY
            : viewport.frame.maxY <= card.frame.minY
        #expect(
            clearsCard,
            "\(context): scroll viewport \(viewport.frame) overlaps dock card \(card.frame)"
        )
    }

    @MainActor
    static func measureTopRowGeometry(
        on session: HostedAccessibilitySession,
        context: String
    ) throws -> TopRowGeometry {
        let frames = Self.framesIncluding(["Song row 1", "Song row 2"], on: session)
        return try Self.topRowGeometry(in: frames, context: context)
    }

    /// Lazy scroll rows materialize after the clip offset settles; polling
    /// for the required row avoids judging realization from an early stable
    /// AX snapshot.
    @MainActor
    static func framesIncluding(
        _ requiredLabels: [String],
        on session: HostedAccessibilitySession
    ) -> [HostedAccessibilityElementFrameInfo] {
        let required = Set(requiredLabels)
        let deadline = Date().addingTimeInterval(2)
        var frames = session.frames()
        while Date() < deadline && !required.isSubset(of: Set(frames.map(\.label))) {
            frames = session.frames()
        }
        return frames
    }

    /// Pitch / top-text-inset / text height measured from ONE unscrolled
    /// (offset-0) walk, where AX frames are valid in this host.
    struct TopRowGeometry {
        let pitch: CGFloat
        let topInset: CGFloat
        let textHeight: CGFloat
    }
    @MainActor
    static func topRowGeometry(
        in frames: [HostedAccessibilityElementFrameInfo],
        context: String
    ) throws -> TopRowGeometry {
        let rowLabels = frames.filter { $0.label.hasPrefix("Song row") }.map { "\($0.label)@\($0.frame)" }
        let row1 = try #require(
            frames.first { $0.label == "Song row 1" },
            "\(context): no row 1 at top; rows=\(rowLabels)"
        )
        let row2 = try #require(
            frames.first { $0.label == "Song row 2" },
            "\(context): no row 2 at top; rows=\(rowLabels)"
        )
        let viewport = try #require(
            frames.first { $0.identifier == "songsScrollView" },
            "\(context): no viewport at top"
        )
        let card = try #require(frames.first { $0.identifier == "dockCard" }, "\(context): no card at top")
        let bottomOrigin = (frames.first { $0.label == "Songs content" }?.frame.minY ?? 0) > card.frame.minY
        let topInset = bottomOrigin
            ? viewport.frame.maxY - row1.frame.maxY
            : row1.frame.minY - viewport.frame.minY
        return TopRowGeometry(
            pitch: abs(row2.frame.minY - row1.frame.minY),
            topInset: topInset,
            textHeight: row1.frame.height
        )
    }

    @MainActor
    static func scrollGeometry(
        on session: HostedAccessibilitySession,
        context: String
    ) throws -> HostedScrollGeometry {
        try #require(session.scrollGeometry(), "\(context): no hosted scroll view geometry")
    }

    /// Pumps the live host (via label walks) until the stand-in's recorded
    /// field-focus value settles, then asserts it.
    @MainActor
    static func waitForSongsFieldFocus(
        _ state: ShellStandInState,
        on session: HostedAccessibilitySession,
        expected: Bool,
        context: String
    ) {
        let deadline = Date().addingTimeInterval(2)
        while state.songsFieldFocused != expected && Date() < deadline {
            _ = session.labels()
        }
        #expect(state.songsFieldFocused == expected, "\(context): field focused=\(state.songsFieldFocused)")
    }

    @MainActor
    static func assertSongsChildStateRetained(
        on session: HostedAccessibilitySession,
        state: ShellStandInState,
        context: String
    ) {
        let labels = session.labels().labels
        #expect(
            labels.contains("Songs pushed detail"),
            "\(context): real stack lost its pushed route while hidden: \(labels)"
        )
        #expect(state.songsPathCount == 1, "\(context): stack path reset to \(state.songsPathCount)")
        #expect(state.songsDraft == "typed-in-songs", "\(context): child draft lost: \(state.songsDraft)")
        #expect(state.appearCounts[.songs] == 1, "\(context): Songs remounted")
    }
}

/// Bounding box of the pixels painted in `hex` (±2 per channel) — locates a
/// dock tile in a hosted raster without assuming text widths.
private func candyTileBounds(hex: UInt32, in bitmap: RasterBitmap) -> CGRect? {
    let expected = rasterPixel(hex: hex)
    var minX = bitmap.width
    var minY = bitmap.height
    var maxX = -1
    var maxY = -1
    for y in 0..<bitmap.height {
        for x in 0..<bitmap.width {
            let pixel = bitmap.pixel(at: y * bitmap.width + x)
            guard abs(Int(pixel.red) - Int(expected.red)) <= 2,
                  abs(Int(pixel.green) - Int(expected.green)) <= 2,
                  abs(Int(pixel.blue) - Int(expected.blue)) <= 2 else { continue }
            minX = min(minX, x)
            maxX = max(maxX, x)
            minY = min(minY, y)
            maxY = max(maxY, y)
        }
    }
    guard maxX >= minX else { return nil }
    return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
}
#endif
