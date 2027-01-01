// VirgoTests/ToyboxListDetailScrollTests.swift
import SwiftUI
import Testing
@testable import Virgo

@Suite("Toybox list/detail scroll preservation")
struct ToyboxListDetailScrollTests {
    #if os(macOS)
    @MainActor
    @Test("hosted scrolling list keeps its document offset through detail, resize and Back")
    func hostedScrollingListPreservesOffset() {
        let state = HostedScrollState()
        let narrow = CGSize(width: 520, height: 320)
        let wide = CGSize(width: 1280, height: 320)
        let session = HostedAccessibilitySession(of: HostedScrollingHarness(state: state), viewport: narrow)
        defer { session.close() }

        let requestedOffset: CGFloat = 240
        let initialOffset = session.scrollTo(y: requestedOffset)
        #expect(
            abs((initialOffset ?? 0) - requestedOffset) < 1,
            "scroll setup must land near \(requestedOffset); got \(String(describing: initialOffset))"
        )

        // Activation hides but must not remount the list. Row 8 sits inside
        // the 240pt-scrolled viewport in the fixed 40pt-row harness.
        let press = session.press(targetLabel: "Row 8")
        #expect(press.found && press.accepted, "press on scrolled row failed")
        #expect(state.selection == "Row 8")
        #expect(
            abs((session.scrollOffset(includeHidden: true) ?? 0) - requestedOffset) < 1,
            "opening detail reset the list scroll offset"
        )

        // Crossing the breakpoint in both directions must not remount it either.
        session.resize(to: wide)
        #expect(
            abs((session.scrollOffset(includeHidden: true) ?? 0) - requestedOffset) < 1,
            "widening to split reset the list scroll offset"
        )
        session.resize(to: narrow)
        #expect(
            abs((session.scrollOffset(includeHidden: true) ?? 0) - requestedOffset) < 1,
            "narrowing back to detail reset the list scroll offset"
        )

        let back = session.press(targetLabel: "Back")
        #expect(back.found && back.accepted, "back press failed")
        #expect(
            abs((session.scrollOffset(includeHidden: true) ?? 0) - requestedOffset) < 1,
            "Back reset the list scroll offset"
        )
    }
    #endif
}

#if os(macOS)
@MainActor
private final class HostedScrollState {
    var selection: String?
}

/// A fixed-row-height scrolling list inside the production frame. The rows
/// intentionally stay plain: this seam tests container identity/scroll state,
/// not row pixels.
private struct HostedScrollingHarness: View {
    @State private var selection: String?
    @State private var showsDetail = false
    let state: HostedScrollState

    var body: some View {
        ToyboxListDetailFrame(
            selection: Binding(
                get: { selection },
                set: { selection = $0; state.selection = $0 }
            ),
            showsDetail: $showsDetail,
            backLabel: "Back",
            list: { select in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(0..<24, id: \.self) { index in
                            Button("Row \(index)") { select("Row \(index)") }
                                .buttonStyle(.plain)
                                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                        }
                    }
                }
            },
            detail: { selected in
                Text("Detail: \(selected)")
            },
            emptyDetail: {
                Text("Pick a row")
            }
        )
    }
}
#endif
