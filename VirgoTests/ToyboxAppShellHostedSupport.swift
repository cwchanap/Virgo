// VirgoTests/ToyboxAppShellHostedSupport.swift
import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
// MARK: - Stand-in harness (production shell only; no real destinations)

/// Reference box for stand-in appearance/activation observations.
final class ShellStandInState {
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
struct ShellStandInView: View {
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

/// The owner of the selected destination, as `ContentView` is in the app.
final class ShellSelection: ObservableObject {
    @Published var destination = AppDestination.songs
}

struct ShellTestHarness: View {
    @ObservedObject var selection = ShellSelection()
    let state: ShellStandInState
    let showsScrollList: Bool
    var showsTintProbe: Bool = false
    var metronomeOversized: Bool = false

    var body: some View {
        ToyboxAppShell(selection: $selection.destination) { destination in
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

// MARK: - Hosted shell test helpers

extension ToyboxAppShellTests {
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

#endif
