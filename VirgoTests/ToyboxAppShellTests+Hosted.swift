// VirgoTests/ToyboxAppShellTests+Hosted.swift
import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
extension ToyboxAppShellTests {
    // MARK: - Hosted shell seam (real ToyboxAppShell, stand-in destinations)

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
    @Test(
        "hosted shell: the destination's ground fills the bottom dock inset",
        arguments: zip(
            [AppDestination.songs, .metronome],
            [ToyboxThemeHex.light.ground, 0xF4EFE4]
        )
    )
    func hostedDestinationSurfaceFillsDockInset(destination: AppDestination, ground: UInt32) throws {
        let bitmap = try rasterizeHostedView(
            ToyboxAppShell(initialDestination: destination) { _ in
                Color.clear
            },
            size: CGSize(width: 1280, height: 832),
            colorScheme: .light
        )

        let x = 8
        let y = bitmap.height - 2
        let pixel = bitmap.pixel(at: y * bitmap.width + x)
        #expect(
            abs(Int(pixel.red) - Int((ground >> 16) & 0xFF)) <= 6
                && abs(Int(pixel.green) - Int((ground >> 8) & 0xFF)) <= 6
                && abs(Int(pixel.blue) - Int(ground & 0xFF)) <= 6
                && pixel.alpha > 200,
            "\(destination) bottom-left dock inset must be \(String(ground, radix: 16)), got \(pixel)"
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

        // The bottom dock contains a tomato Songs tile whose antialiased edges can
        // satisfy this loose red predicate; scan only the destination content above it.
        let contentPixelCount = (bitmap.height - 100) * bitmap.width
        let vermillionPixels = (0..<contentPixelCount).reduce(0) { total, index in
            let pixel = bitmap.pixel(at: index)
            let isVermillion = pixel.alpha > 200
                && pixel.red > 150
                && pixel.green < 100
                && pixel.blue < 90
            return total + (isVermillion ? 1 : 0)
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
}
#endif
