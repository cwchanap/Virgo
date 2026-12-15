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
        let iconRowTotal = 4 * ToyboxMetrics.dockIconButtonWidth
            + 3 * ToyboxMetrics.dockGap
            + 2 * ToyboxMetrics.dockPadding
        #expect(iconRowTotal == 284)
        #expect(iconRowTotal <= 320, "icon row must fit a 320pt split")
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

        Self.pressDock(on: session, .scores, context: "Metronome→Scores")
        #expect(state.appearCounts[.scores] == 1)
        Self.pressDock(on: session, .settings, context: "Scores→Settings")
        #expect(state.appearCounts[.settings] == 1)

        Self.pressDock(on: session, .songs, context: "Settings→Songs")
        Self.assertSongsChildStateRetained(on: session, state: state, context: "after Settings→Songs")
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
        try Self.assertFinalRowClearsDockCard(on: session, context: "short window 520×480")
    }

    @MainActor
    @Test("hosted shell: final row clears the dock card at accessibility text size in a short window")
    func hostedFinalRowClearsDockCardAtLargeText() throws {
        let state = ShellStandInState()
        let session = HostedAccessibilitySession(
            of: ShellTestHarness(state: state, showsScrollList: true)
                .environment(\.dynamicTypeSize, .accessibility3),
            viewport: CGSize(width: 520, height: 480)
        )
        defer { session.close() }

        try Self.assertFinalRowClearsDockCard(on: session, context: "accessibility3 520×480")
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

        let clicked = session.click(targetLabel: "Songs draft field")
        #expect(clicked, "click on Songs draft field failed")
        Self.waitForSongsFieldFocus(state, on: session, expected: true, context: "after field click")

        Self.pressDock(on: session, .metronome, context: "switch away from focused field")
        Self.waitForSongsFieldFocus(state, on: session, expected: false, context: "after switch to Metronome")

        Self.pressDock(on: session, .songs, context: "switch back to Songs")
        #expect(state.songsFieldFocused == false, "returning must not refocus the previously focused field")
    }
#endif
}

#if os(macOS)
// MARK: - Stand-in harness (production shell only; no real destinations)

/// Reference box for stand-in appearance/activation observations.
private final class ShellStandInState {
    var appearCounts: [AppDestination: Int] = [:]
    var activeByDestination: [AppDestination: Bool] = [:]
    var songsDraft = "empty"
    var songsPathCount = 0
    var songsFieldFocused = false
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

    @Environment(\.isDestinationActive) private var isDestinationActive
    @State private var draft = "empty"
    @State private var path: [String] = []
    @FocusState private var songsFieldFocused: Bool

    var body: some View {
        Group {
            if destination == .songs {
                songsStandIn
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
                Button("Type draft") { draft = "typed-in-songs" }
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
        VStack(alignment: .leading, spacing: 0) {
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

    var body: some View {
        ToyboxAppShell { destination in
            ShellStandInView(destination: destination, state: state, showsScrollList: showsScrollList)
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

    /// Scrolls the Songs list fully to the bottom, then asserts the
    /// SCROLL VIEWPORT ends at or above the dock CARD's top edge — the
    /// reserved-inset boundary (the final row can only be fully visible
    /// above the card if the viewport itself clears it). AX frames for
    /// scroll CONTENT children vend stale/unsettled coordinates in this
    /// host (observed y≈98728), so the viewport frame — not a row frame —
    /// is the reliable probe. Frame origin (top- vs bottom-origin screen
    /// coords) varies by walk, so calibrate it per walk from the known-
    /// top "Songs content" marker before comparing.
    @MainActor
    static func assertFinalRowClearsDockCard(
        on session: HostedAccessibilitySession,
        context: String
    ) throws {
        _ = session.labels()
        _ = session.scrollTo(y: 100_000)
        _ = session.labels()
        let frames = session.frames()
        let card = try #require(
            frames.first { $0.identifier == "dockCard" },
            "\(context): dock card missing from AX frames: \(frames.map(\.identifier))"
        )
        let viewport = try #require(
            frames.first { $0.identifier == "songsScrollView" },
            "\(context): scroll viewport missing from AX frames: \(frames.map(\.identifier))"
        )
        let topMarker = try #require(
            frames.first { $0.label == "Songs content" },
            "\(context): Songs content marker missing: \(frames.map(\.label))"
        )
        let bottomOrigin = topMarker.frame.minY > card.frame.minY
        let clears = bottomOrigin
            ? viewport.frame.minY >= card.frame.maxY
            : viewport.frame.maxY <= card.frame.minY
        #expect(
            clears,
            """
            \(context): scroll viewport \(viewport.frame) overlaps dock card \
            \(card.frame) (bottomOrigin=\(bottomOrigin))
            """
        )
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
#endif
