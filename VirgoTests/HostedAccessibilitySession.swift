//
//  HostedAccessibilitySession.swift
//  VirgoTests
//
//  Long-lived offscreen hosted mount for macOS accessibility probes.
//

import SwiftUI
import Foundation
import Testing

#if os(macOS)
import AppKit

/// Measured AppKit geometry of a hosted scroll view (see
/// `HostedAccessibilitySession.scrollGeometry()`).
struct HostedScrollGeometry {
    let contentHeight: CGFloat
    let viewportHeight: CGFloat
    let offset: CGFloat
}

/// A long-lived hosted mount: ONE `NSHostingView` in ONE offscreen `NSWindow`
/// that stays alive across label walks, presses and resizes — for tests that
/// must drive every transition on the same live host (the per-call helpers
/// above each mount a fresh host). `close()` restores the window and the
/// prior enhanced-UI value; wrap the session in `defer { session.close() }`.
@MainActor
final class HostedAccessibilitySession {
    private let hostingView: NSHostingView<AnyView>
    private let window: NSWindow
    private let restoreEnhancedUI: () -> Void
    /// Windows that already existed when the session mounted (the test host's
    /// own app window among them) — presented sheets are the NEW windows.
    private let windowsAtInit: Set<ObjectIdentifier>

    init<Content: View>(of content: Content, viewport: CGSize) {
        hostingView = NSHostingView(rootView: AnyView(content))
        hostingView.frame = CGRect(origin: .zero, size: viewport)
        window = NSWindow(
            contentRect: CGRect(origin: .zero, size: viewport),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = hostingView
        window.orderBack(nil)
        restoreEnhancedUI = setEnhancedUserInterface()
        hostingView.layoutSubtreeIfNeeded()
        hostingView.displayIfNeeded()
        windowsAtInit = Set(NSApp.windows.map(ObjectIdentifier.init))
    }

    /// Visible windows created after this session mounted (presented sheets),
    /// excluding the session's own window and any pre-existing app windows.
    private var newWindows: [NSWindow] {
        NSApp.windows.filter {
            $0 !== window && $0.isVisible && !windowsAtInit.contains(ObjectIdentifier($0))
        }
    }

    /// Resizes the SAME live host (window content + hosting view) so SwiftUI
    /// re-renders live at the new size; callers observe via `labels()`.
    func resize(to size: CGSize) {
        window.setContentSize(size)
        hostingView.frame = CGRect(origin: .zero, size: size)
    }

    /// Drags with the mouse, through the window's own event handling. Points are
    /// in the screen coordinates of `frames()`. `whileHeld` runs before the release.
    func drag(from start: CGPoint, by distance: CGSize, whileHeld: () -> Void = {}) {
        let steps = 5
        func send(_ type: NSEvent.EventType, step: Int) {
            let part = CGFloat(step) / CGFloat(steps)
            let point = CGPoint(x: start.x + distance.width * part, y: start.y + distance.height * part)
            let event = NSEvent.mouseEvent(
                with: type, location: window.convertPoint(fromScreen: point), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
            )
            if let event { window.sendEvent(event) }
            pump()
        }
        send(.leftMouseDown, step: 0)
        for step in 1...steps { send(.leftMouseDragged, step: step) }
        whileHeld()
        send(.leftMouseUp, step: steps)
    }

    /// Scrolls the first hosted `NSScrollView` on the live mount and returns
    /// the post-clamp document offset it actually reached.
    @discardableResult
    func scrollTo(y: CGFloat) -> CGFloat? {
        guard let scrollView = firstHostedScrollView(in: hostingView) else { return nil }
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: y))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        pump()
        return scrollView.contentView.bounds.origin.y
    }

    /// The live first-scroll-view document offset after one layout pass.
    /// `includeHidden` is for retention tests that intentionally measure a
    /// kept-mounted hidden list; normal probes target only the visible tree.
    func scrollOffset(includeHidden: Bool = false) -> CGFloat? {
        pump()
        return firstHostedScrollView(in: hostingView, includeHidden: includeHidden)?.contentView.bounds.origin.y
    }

    /// Measured geometry of the first hosted scroll view after one layout
    /// pass: total content height (`documentView` frame), visible viewport
    /// height (clip bounds), and current document offset. This is AppKit
    /// layout geometry — not AX frames — so bottom-validity math
    /// (`max(0, contentHeight − viewportHeight)`) does not depend on the
    /// stale AX coordinates scroll children can vend in this host.
    func scrollGeometry() -> HostedScrollGeometry? {
        pump()
        guard let scrollView = firstHostedScrollView(in: hostingView),
              let documentView = scrollView.documentView else { return nil }
        return HostedScrollGeometry(
            contentHeight: documentView.frame.height,
            viewportHeight: scrollView.contentView.bounds.height,
            offset: scrollView.contentView.bounds.origin.y
        )
    }

    /// Screen rect of the hosting view in the same bottom-left-origin
    /// screen coordinates AX frames report — the window bound for
    /// containment assertions (dock card / viewport vs hosting window).
    var hostingWindowFrame: CGRect {
        pump()
        let bounds = hostingView.convert(hostingView.bounds, to: nil)
        return window.convertToScreen(bounds)
    }

    /// Live walks collecting labeled/identified element frames until the
    /// frame set survives one full poll unchanged (bounded) — the geometry
    /// companion to `labels()` for containment/clearance probes on the
    /// same live host. Frames are in macOS screen coordinates
    /// (bottom-left origin): LARGER maxY is HIGHER on screen, so a lower
    /// element has the smaller maxY — callers must not read them as
    /// top-origin.
    func frames() -> [HostedAccessibilityElementFrameInfo] {
        let deadline = Date().addingTimeInterval(2)
        var frames = walkElementFrames(roots: [hostingView, window])
        var previousSignature: [String] = []
        while Date() < deadline {
            let signature = frames.map { "\($0.identifier)|\($0.label)|\($0.frame)" }
            if signature == previousSignature, !signature.isEmpty { break }
            previousSignature = signature
            pump()
            frames = walkElementFrames(roots: [hostingView, window])
        }
        return frames
    }

    /// Walks the live accessibility tree until the label set survives one
    /// full poll unchanged (or the bounded deadline passes) — the same
    /// bounded-stability ritual as `hostedAccessibilityLabels(of:viewport:)`.
    func labels() -> HostedAccessibilityDump {
        let deadline = Date().addingTimeInterval(2)
        var dump = walkAccessibilityTree(roots: [hostingView, window])
        var previousLabels: [String] = []
        while Date() < deadline, dump.labels.isEmpty || dump.labels != previousLabels {
            previousLabels = dump.labels
            pump()
            dump = walkAccessibilityTree(roots: [hostingView, window])
        }
        return dump
    }

    /// Polls the live tree until the element labeled `targetLabel`
    /// materializes, then presses it — same bounded ritual as
    /// `hostedPerformPress(of:viewport:targetLabel:)`.
    func press(targetLabel: String) -> (found: Bool, accepted: Bool) {
        let deadline = Date().addingTimeInterval(2)
        var outcome = (found: false, accepted: false)
        repeat {
            pump()
            outcome = pressLabeledElement(roots: [hostingView, window], targetLabel: targetLabel)
        } while !outcome.found && Date() < deadline
        return outcome
    }

    /// What a VoiceOver swipe up or down does on an adjustable element.
    func adjust(targetLabel: String, up: Bool) -> (found: Bool, accepted: Bool) {
        let name = up ? "accessibilityPerformIncrement" : "accessibilityPerformDecrement"
        pump()
        let outcome = pressLabeledElement(
            roots: [hostingView, window], targetLabel: targetLabel, selector: NSSelectorFromString(name)
        )
        pump()
        return outcome
    }

    /// Role, value and selection of the first element labeled `label`, once it is there.
    func node(labeled label: String) -> HostedAccessibilityNodeInfo? {
        let deadline = Date().addingTimeInterval(2)
        var node: HostedAccessibilityNodeInfo?
        repeat {
            pump()
            node = labeledNodeInfo(roots: [hostingView, window], targetLabel: label)
        } while node == nil && Date() < deadline
        return node
    }

    /// Dispatches a REAL mouse click at the center of the first element
    /// labeled `targetLabel` (AX frames are screen coordinates, bottom-left
    /// origin — converted to window points here). Dock buttons refuse the
    /// accessibility press (`accessibilityPerformPress` returns false), so
    /// destination switches go through hit geometry instead.
    @discardableResult
    func click(targetLabel: String) -> Bool {
        let deadline = Date().addingTimeInterval(2)
        var found = false
        repeat {
            pump()
            if let frame = firstFrame(labeled: targetLabel, roots: [hostingView, window]) {
                let point = NSPoint(
                    x: frame.midX - window.frame.minX,
                    y: frame.midY - window.frame.minY
                )
                dispatchClick(at: point, in: window)
                found = true
            }
        } while !found && Date() < deadline
        return found
    }

    /// Focuses the text field labeled `targetLabel` WITHOUT dispatching
    /// any mouse event: locates the platform text view whose
    /// window-converted frame contains the element's AX frame center and
    /// makes it the window's first responder (the same end state a click
    /// produces, minus AppKit mouse tracking). A synthetic mouse-down
    /// into a text view wedges headless CI forever — `NSTextView.mouseDown`
    /// tracks in a nested event loop waiting for a mouse-up no delivery
    /// mechanism reached on the CI OS (watchdog stacks e55cd1bb/c7d6878)
    /// — so this path contains no mouse event at all. AX-press was tried
    /// first: it neither accepts nor focuses a text field here. The
    /// platform class differs by OS (`NSTextField` on the CI image,
    /// SwiftUI's internal text-field view locally), hence the
    /// type-name match; `hitTest` cannot be used because SwiftUI's
    /// graphics host view declines hit-testing for its subtree.
    @discardableResult
    func focusTextField(labeled targetLabel: String) -> Bool {
        let deadline = Date().addingTimeInterval(2)
        repeat {
            pump()
            if let frame = firstFrame(labeled: targetLabel, roots: [hostingView, window]) {
                let windowPoint = NSPoint(
                    x: frame.midX - window.frame.minX,
                    y: frame.midY - window.frame.minY
                )
                if let field = deepestTextField(containing: windowPoint) {
                    let focused = window.makeFirstResponder(field)
                    pump()
                    if focused {
                        return true
                    }
                }
            }
        } while Date() < deadline
        return false
    }

    /// Deepest view in the hosting subtree that is a platform text field
    /// (`NSTextField` or SwiftUI's internal equivalent) and whose
    /// window-space frame contains `windowPoint`.
    private func deepestTextField(containing windowPoint: NSPoint) -> NSView? {
        var best: (view: NSView, depth: Int)?
        func visit(_ view: NSView, _ depth: Int) {
            if view.isHidden { return }
            let isTextField = view is NSTextField
                || String(describing: type(of: view)).contains("TextField")
            if isTextField {
                let windowFrame = view.convert(view.bounds, to: nil)
                if windowFrame.contains(windowPoint), depth > (best?.depth ?? -1) {
                    best = (view, depth)
                }
            }
            view.subviews.forEach { visit($0, depth + 1) }
        }
        visit(hostingView, 0)
        return best?.view
    }

    /// The first visible app window other than the session's own — i.e. a
    /// sheet presented from the hosted content. Polls briefly while a
    /// presentation animates in.
    func presentedSheetWindow() -> NSWindow? {
        let deadline = Date().addingTimeInterval(2)
        var sheet: NSWindow?
        repeat {
            pump()
            sheet = newWindows.first
        } while sheet == nil && Date() < deadline
        return sheet
    }

    /// Polls the live tree until nothing this session presented is still on
    /// screen — the bounded check callers need to judge what a dismissal
    /// changed (the sheet's own update rides these pumps).
    func waitUntilSheetsDismissed(timeout: TimeInterval = 3) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !newWindows.isEmpty, Date() < deadline {
            await Task.yield()
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        return newWindows.isEmpty
    }

    /// Presses a labeled element in a presented sheet window (sheets are
    /// separate `NSWindow`s, outside this session's own tree).
    func pressInPresentedSheet(targetLabel: String) -> (found: Bool, accepted: Bool) {
        let deadline = Date().addingTimeInterval(2)
        var outcome = (found: false, accepted: false)
        repeat {
            pump()
            outcome = pressLabeledElement(roots: newWindows, targetLabel: targetLabel)
        } while !outcome.found && Date() < deadline
        return outcome
    }

    /// Whether some window this session presented currently shows an element
    /// labeled `label`. One bounded check — poll with the established
    /// yield/runloop idiom in the caller.
    func presentedSheetShows(label: String) -> Bool {
        pump()
        return firstFrame(labeled: label, roots: newWindows) != nil
    }

    /// The live host cached into a bitmap rep after one layout pass in
    /// `colorScheme` — the shared primitive behind `snapshot` and `bitmap`.
    private func cachedRep(colorScheme: ColorScheme) throws -> NSBitmapImageRep {
        hostingView.appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
        pump()
        hostingView.displayIfNeeded()
        let rep = try #require(hostingView.bitmapImageRepForCachingDisplay(in: hostingView.bounds))
        hostingView.cacheDisplay(in: hostingView.bounds, to: rep)
        return rep
    }

    /// Writes what the host shows now as a PNG, for a person to compare with the boards.
    func snapshot(to url: URL, colorScheme: ColorScheme) throws {
        let rep = try cachedRep(colorScheme: colorScheme)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try #require(rep.representation(using: .png, properties: [:])).write(to: url)
    }

    /// The live host as a scale-1 raster bitmap — the snapshot's pixels
    /// without the file, for in-test pixel probes.
    func bitmap(colorScheme: ColorScheme) throws -> RasterBitmap {
        let cgImage = try #require(cachedRep(colorScheme: colorScheme).cgImage, "no cached CGImage")
        return try rasterBitmap(from: cgImage, size: hostingView.bounds.size)
    }

    /// Orders the window out and restores the prior enhanced-UI value.
    func close() {
        window.orderOut(nil)
        restoreEnhancedUI()
    }

    private func pump() {
        RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        hostingView.layoutSubtreeIfNeeded()
    }
}
#endif
