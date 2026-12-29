//
//  ToyboxConfirmationHostedTests.swift
//  VirgoTests
//
//  Hosted layout of the confirm sheet's content (VIRGO-39 fix round 2): the
//  card hugs its content when it fits, and scrolls when it does not — at a
//  height smaller than its content the Cancel button is reachable by
//  scrolling instead of being clipped. Fix round 3 adds the near-fit case: a
//  real macOS sheet proposes a few points less than the card's ideal, the
//  scroll branch is chosen over a hair's overflow, and it must then draw no
//  scrollbar.
//

import SwiftUI
import Testing
@testable import Virgo

#if os(macOS)
import AppKit

@Suite("Toybox confirmation hosted", .serialized)
@MainActor
struct ToyboxConfirmationHostedTests {
    /// The confirm's sheet content mounted exactly as production presents
    /// it: the modifier's `sheetContent` inside the real shared sheet chrome.
    private func confirmCanvas(message: String) -> some View {
        let modifier = ToyboxConfirmationModifier(
            isPresented: .constant(false),
            title: "Delete song?",
            message: message,
            confirmLabel: "Delete",
            cancelLabel: "Cancel",
            confirmSystemImage: "trash",
            isConfirmDisabled: false,
            onConfirm: {}
        )
        return ToyboxSheetChrome(style: .floating, isCompactWidth: false) {
            modifier.sheetContent(style: .floating)
        }
        .toyboxSurface()
    }

    @Test("a confirm taller than the sheet scrolls its Cancel button into view")
    func confirmationScrollsWhenItDoesNotFit() throws {
        let longMessage = String(repeating: "This removes the song's charts and audio. ", count: 8)
        let viewport = CGSize(width: 520, height: 240)
        let canvas = confirmCanvas(message: longMessage)
        let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: viewport)
        defer { window.orderOut(nil) }

        let scrollView = try #require(firstHostedScrollView(in: hostingView), "confirm did not scroll")
        let clip = scrollView.contentView
        let maxOffset = max(0, (scrollView.documentView?.bounds.height ?? 0) - clip.bounds.height)
        #expect(maxOffset > 0, "nothing to scroll: the confirm fit after all")
        clip.scroll(to: NSPoint(x: 0, y: maxOffset))
        scrollView.reflectScrolledClipView(clip)
        hostingView.layoutSubtreeIfNeeded()

        let scrolled = hostedAccessibilityFrames(in: window, hostingView: hostingView)
        let cancelRect = SongSheetHostedSupport.viewportRect(
            try #require(scrolled.first { $0.label == "Cancel" }, "no Cancel after scrolling").frame,
            windowFrame: SongSheetHostedSupport.windowFrame(of: window, viewport: viewport)
        )
        #expect(
            CGRect(origin: .zero, size: viewport).insetBy(dx: -2, dy: -2).contains(cancelRect),
            "Cancel not reachable by scrolling: \(cancelRect)"
        )
    }

    /// The fixed-size card's ideal height, measured by rasterizing the bare
    /// card at `width` and reading its painted bounds.
    private func bareCardIdealHeight(message: String, width: CGFloat) throws -> CGFloat {
        let bitmap = try rasterizeHostedView(
            ToyboxConfirmationCard(
                title: "Delete song?",
                message: message,
                confirmLabel: "Delete",
                onCancel: {},
                onConfirm: {}
            )
            .fixedSize(horizontal: false, vertical: true),
            size: CGSize(width: width, height: 800),
            colorScheme: .light
        )
        return CGFloat(try #require(
            SongSheetHostedSupport.cardBounds(of: bitmap, cardColor: SongSheetHostedSupport.lightCard),
            "no card in the render"
        ).height)
    }

    /// Reproduces the VIRGO-39 CI defect: a real macOS sheet proposes a few
    /// points less than the card's ideal (window chrome/safe-area inset), so
    /// `ViewThatFits` picks the scroll branch over a hair's overflow. The
    /// branch must then draw no scrollbar over the fully visible content.
    @Test("a near-fit confirm's scroll branch draws no scrollbar")
    func confirmationScrollBranchDrawsNoScrollbar() throws {
        let message = "This removes the song's charts and audio from this device and permanently deletes its scores."
        // The canvas gives the card the viewport minus the chrome's 26pt
        // side padding; measure the ideal height at that width.
        let windowWidth: CGFloat = 520
        let cardWidth = windowWidth - 2 * ToyboxMetrics.sheetPadding
        let cardIdealHeight = try bareCardIdealHeight(message: message, width: cardWidth)
        // An 8pt shortfall stands in for the real sheet's few-point inset:
        // small enough to prove the near-fit case, big enough to survive
        // rounding. Production pins no constant — the branch is chosen by
        // ViewThatFits exactly as before.
        let viewport = CGSize(width: windowWidth, height: 2 * ToyboxMetrics.sheetPadding + cardIdealHeight - 8)
        let canvas = confirmCanvas(message: message)
        let (window, hostingView) = SongSheetHostedSupport.mount(canvas, viewport: viewport)
        defer { window.orderOut(nil) }

        // The scroll branch was selected and its content overflows a hair —
        // the CI condition.
        let scrollView = try #require(firstHostedScrollView(in: hostingView), "scroll branch not selected")
        let overflow = (scrollView.documentView?.bounds.height ?? 0) - scrollView.contentView.bounds.height
        #expect(overflow > 0, "expected the few-point shortfall to reproduce; overflow \(overflow)")
        // And despite the overflow, no scrollbar: `showsIndicators: false`
        // removes the AppKit scroller outright (hosted probes showed
        // `.scrollIndicators(.hidden)` leaves it fully visible on macOS).
        #expect(!scrollView.hasVerticalScroller, "the confirm's scroll branch drew a scrollbar")
    }

    @Test("a confirm that fits hugs its content with no surplus height")
    func confirmationHugsWhenItFits() throws {
        let viewport = CGSize(width: 520, height: 640)
        let message = "This removes the song's charts and audio from this device and permanently deletes its scores."
        // Through the real chrome + ViewThatFits…
        let presented = confirmCanvas(message: message)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        // …the card is exactly as tall as its own ideal size — no surplus,
        // no fill: the two renders differ only in the ViewThatFits wrapper.
        let bare = ToyboxConfirmationCard(
            title: "Delete song?",
            message: message,
            confirmLabel: "Delete",
            onCancel: {},
            onConfirm: {}
        )
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, maxHeight: .infinity)

        func cardHeight(_ view: some View) throws -> CGFloat {
            let bitmap = try rasterizeHostedView(view, size: viewport, colorScheme: .light)
            let card = try #require(
                SongSheetHostedSupport.cardBounds(of: bitmap, cardColor: SongSheetHostedSupport.lightCard),
                "no card in the render"
            )
            return CGFloat(card.height)
        }
        let presentedHeight = try cardHeight(presented)
        let bareHeight = try cardHeight(bare)
        #expect(
            abs(presentedHeight - bareHeight) <= 1,
            "presented card \(presentedHeight) vs bare ideal \(bareHeight)"
        )
        #expect(presentedHeight < viewport.height - 100, "card must not fill the tall viewport")
    }
}
#endif
