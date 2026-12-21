//
//  HostedAccessibilityProbe.swift
//  VirgoTests
//
//  HPA-166 Task 9 review fix — hosted macOS accessibility-tree traversal
//  for mounted-notation tests: window hosting, enhanced-UI enablement,
//  and informal-protocol label readback.
//

import SwiftUI
import Foundation
import Testing
@testable import Virgo

#if os(macOS)
import AppKit
import ApplicationServices

/// Measured AppKit geometry of a hosted scroll view (see
/// `HostedAccessibilitySession.scrollGeometry()`).
struct HostedScrollGeometry {
    let contentHeight: CGFloat
    let viewportHeight: CGFloat
    let offset: CGFloat
}

/// Labels plus a diagnostic kind-per-node dump so an empty traversal says
/// *what* the tree exposed instead of a bare `[]`.
struct HostedAccessibilityDump {
    let labels: [String]
    let nodeKinds: [String]
}

/// Calls a no-arg accessibility selector returning a string, when the
/// object implements the informal protocol member.
private func performAXString(_ object: NSObject, _ selector: Selector) -> String? {
    guard object.responds(to: selector) else { return nil }
    return object.perform(selector)?.takeUnretainedValue() as? String
}

/// Calls a no-arg accessibility selector returning an array, when the
/// object implements the informal protocol member.
private func performAXList(_ object: NSObject, _ selector: Selector) -> [Any]? {
    guard object.responds(to: selector) else { return nil }
    return object.perform(selector)?.takeUnretainedValue() as? [Any]
}

/// Hidden platform subtrees must be skipped even though this probe walks raw
/// subviews as a materialization fallback: real accessibility traversal cannot
/// reach them through the platform tree.
private func shouldSkipAccessibilitySubtree(_ object: NSObject) -> Bool {
    guard let view = object as? NSView else { return false }
    return view.isHidden
}

/// Mounts the production sheet branch in a real `NSHostingView` inside an
/// offscreen window and walks its accessibility tree — collecting every
/// non-empty VoiceOver label. SwiftUI's `AccessibilityNode` conforms to
/// the informal `NSAccessibility` protocol, so `accessibilityLabel` /
/// `accessibilityChildren` are dispatched dynamically rather than through
/// a Swift-visible member.
@MainActor
func hostedAccessibilityLabels(
    of sheet: MountedSheet,
    viewport: CGSize
) -> HostedAccessibilityDump {
    hostedAccessibilityLabels(
        of: GeometryReader { proxy in
            sheet.gameplayView.sheetMusicView(
                geometry: proxy,
                colors: .dark,
                cardColor: ToyboxTheme.dark.card
            )
        }
        .frame(width: viewport.width, height: viewport.height),
        viewport: viewport
    )
}

@MainActor
func hostedAccessibilityLabels<Content: View>(
    of content: Content,
    viewport: CGSize
) -> HostedAccessibilityDump {
    let hostingView = NSHostingView(rootView: AnyView(content))
    hostingView.frame = CGRect(origin: .zero, size: viewport)
    let window = NSWindow(
        contentRect: CGRect(origin: .zero, size: viewport),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    window.contentView = hostingView
    window.orderBack(nil)
    defer { window.orderOut(nil) }

    // The prior application-element value is captured verbatim inside and
    // the returned closure restores it — run in `defer` so the probe
    // cannot leak global accessibility state into the rest of the test
    // host, even on failure.
    let restoreEnhancedUI = setEnhancedUserInterface()
    defer { restoreEnhancedUI() }

    hostingView.layoutSubtreeIfNeeded()
    hostingView.displayIfNeeded()

    // The accessibility subtree materializes asynchronously: pump the run
    // loop in short increments and re-walk until the label set survives one
    // full poll unchanged — first appearance can precede the rest of the
    // subtree materializing — or the bounded deadline passes, never a fixed
    // sleep. For an unlabeled mount the full window doubles as the
    // observation period before judging absence.
    let deadline = Date().addingTimeInterval(2)
    var dump = walkAccessibilityTree(roots: [hostingView, window])
    var previousLabels: [String] = []
    while Date() < deadline,
          dump.labels.isEmpty || dump.labels != previousLabels {
        previousLabels = dump.labels
        RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        hostingView.layoutSubtreeIfNeeded()
        dump = walkAccessibilityTree(roots: [hostingView, window])
    }
    return dump
}

/// Presses the accessibility element labeled `targetLabel` inside a hosted
/// mount — same offscreen-window + enhanced-UI ritual as
/// `hostedAccessibilityLabels`. Polls until the element materializes or the
/// bounded deadline passes. Returns whether a labeled pressable element was
/// found and accepted the press, so tests can assert hosted control actions.
@MainActor
func hostedPerformPress<Content: View>(
    of content: Content,
    viewport: CGSize,
    targetLabel: String
) -> (found: Bool, accepted: Bool) {
    let hostingView = NSHostingView(rootView: AnyView(content))
    hostingView.frame = CGRect(origin: .zero, size: viewport)
    let window = NSWindow(
        contentRect: CGRect(origin: .zero, size: viewport),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    window.contentView = hostingView
    window.orderBack(nil)
    defer { window.orderOut(nil) }

    let restoreEnhancedUI = setEnhancedUserInterface()
    defer { restoreEnhancedUI() }

    hostingView.layoutSubtreeIfNeeded()
    hostingView.displayIfNeeded()

    let deadline = Date().addingTimeInterval(2)
    var outcome = (found: false, accepted: false)
    repeat {
        RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        hostingView.layoutSubtreeIfNeeded()
        outcome = pressLabeledElement(roots: [hostingView, window], targetLabel: targetLabel)
    } while !outcome.found && Date() < deadline
    return outcome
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

/// Role/value readback for the accessibility node labeled `targetLabel`, so
/// tests can assert native control semantics (e.g. a Toggle exposing a real
/// checkbox/switch role with a 0/1 value).
struct HostedAccessibilityNodeInfo {
    let label: String
    let role: String?
    let value: String?
    /// `isAccessibilitySelected` — the macOS readback of the `.isSelected` trait.
    let isSelected: Bool?
    /// `accessibilityHelp` — the macOS readback of `.help` / AXHelp.
    let help: String?
}

/// Mounts the content and finds the first element labeled `targetLabel`,
/// reading its informal `accessibilityRole` / `accessibilityValue` — same
/// offscreen-window + enhanced-UI + polling ritual as `hostedAccessibilityLabels`.
@MainActor
func hostedAccessibilityNode<Content: View>(
    of content: Content,
    viewport: CGSize,
    targetLabel: String
) -> HostedAccessibilityNodeInfo? {
    let hostingView = NSHostingView(rootView: AnyView(content))
    hostingView.frame = CGRect(origin: .zero, size: viewport)
    let window = NSWindow(
        contentRect: CGRect(origin: .zero, size: viewport),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    window.contentView = hostingView
    window.orderBack(nil)
    defer { window.orderOut(nil) }

    let restoreEnhancedUI = setEnhancedUserInterface()
    defer { restoreEnhancedUI() }

    hostingView.layoutSubtreeIfNeeded()
    hostingView.displayIfNeeded()

    let deadline = Date().addingTimeInterval(2)
    var info: HostedAccessibilityNodeInfo?
    repeat {
        RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        hostingView.layoutSubtreeIfNeeded()
        info = labeledNodeInfo(roots: [hostingView, window], targetLabel: targetLabel)
    } while info == nil && Date() < deadline
    return info
}

/// Breadth-first walk (same queue discipline as `walkAccessibilityTree`) that
/// returns the first labeled node matching `targetLabel` with its role/value.
private func labeledNodeInfo(
    roots: [Any],
    targetLabel: String
) -> HostedAccessibilityNodeInfo? {
    var queue = roots
    var visited = Set<ObjectIdentifier>()
    var head = 0
    while head < queue.count {
        let element = queue[head]
        head += 1
        guard let object = element as? NSObject,
              visited.insert(ObjectIdentifier(object)).inserted else { continue }
        if shouldSkipAccessibilitySubtree(object) { continue }
        let label = performAXString(object, NSSelectorFromString("accessibilityLabel"))
        if label == targetLabel {
            return HostedAccessibilityNodeInfo(
                label: label ?? "",
                role: performAXString(object, NSSelectorFromString("accessibilityRole")),
                // Custom SwiftUI elements (e.g. ToyboxSlider) expose their
                // `.accessibilityValue` string as `accessibilityValueDescription`
                // on macOS rather than through `accessibilityValue`.
                value: performAXValueString(object)
                    ?? performAXString(object, NSSelectorFromString("accessibilityValueDescription")),
                isSelected: performAXBool(object, NSSelectorFromString("isAccessibilitySelected")),
                help: performAXString(object, NSSelectorFromString("accessibilityHelp"))
            )
        }
        var children = performAXList(object, NSSelectorFromString("accessibilityChildren")) ?? []
        children += performAXList(
            object, NSSelectorFromString("accessibilityChildrenInNavigationOrder")
        ) ?? []
        if let view = object as? NSView {
            children += view.subviews
        }
        queue.append(contentsOf: children)
    }
    return nil
}

/// One accessibility element's frame (macOS screen coordinates,
/// bottom-left origin — larger maxY is higher) from the hosted tree —
/// the geometry probe for constrained-layout checks (fit/overlap
/// assertions that labels alone cannot make).
struct HostedAccessibilityElementFrameInfo {
    let identifier: String
    let label: String
    let frame: CGRect
    /// `isAccessibilityEnabled` — the macOS readback of the `.disabled` state.
    let isEnabled: Bool?
    /// `accessibilityHelp` — the macOS readback of `.help` / AXHelp.
    let help: String?
    /// Non-empty identifiers of accessibility ancestors, outermost first.
    let ancestorIdentifiers: [String]
}

private let accessibilityFrameSelector = NSSelectorFromString("accessibilityFrame")

/// Reads `accessibilityFrame` (an `NSRect` by value) through the same IMP
/// dispatch as `performAccessibilityPress` — `NSObject.perform` cannot
/// transport struct returns.
private func performAXFrame(_ object: NSObject) -> CGRect? {
    guard object.responds(to: accessibilityFrameSelector) else { return nil }
    typealias FrameIMP = @convention(c) (NSObject, Selector) -> NSRect
    let imp = object.method(for: accessibilityFrameSelector)
    return unsafeBitCast(imp, to: FrameIMP.self)(object, accessibilityFrameSelector)
}

/// Breadth-first walk collecting frames for every labeled/identified
/// element under `roots` (same queue discipline as `walkAccessibilityTree`).
private func walkElementFrames(roots: [Any]) -> [HostedAccessibilityElementFrameInfo] {
    var frames: [HostedAccessibilityElementFrameInfo] = []
    var queue = roots.map { (element: $0, ancestorIdentifiers: [String]()) }
    var visited = Set<ObjectIdentifier>()
    var head = 0
    while head < queue.count {
        let entry = queue[head]
        head += 1
        let element = entry.element
        guard let object = element as? NSObject,
              visited.insert(ObjectIdentifier(object)).inserted else { continue }
        if shouldSkipAccessibilitySubtree(object) { continue }
        let label = performAXString(object, NSSelectorFromString("accessibilityLabel")) ?? ""
        let identifier = performAXString(object, NSSelectorFromString("accessibilityIdentifier")) ?? ""
        if !label.isEmpty || !identifier.isEmpty,
           let frame = performAXFrame(object), frame != .zero {
            frames.append(
                HostedAccessibilityElementFrameInfo(
                    identifier: identifier,
                    label: label,
                    frame: frame,
                    isEnabled: performAXBool(object, NSSelectorFromString("isAccessibilityEnabled")),
                    help: performAXString(object, NSSelectorFromString("accessibilityHelp")),
                    ancestorIdentifiers: entry.ancestorIdentifiers
                )
            )
        }
        var children = performAXList(object, NSSelectorFromString("accessibilityChildren")) ?? []
        children += performAXList(
            object, NSSelectorFromString("accessibilityChildrenInNavigationOrder")
        ) ?? []
        if let view = object as? NSView {
            children += view.subviews
        }
        let childAncestors = identifier.isEmpty
            ? entry.ancestorIdentifiers
            : entry.ancestorIdentifiers + [identifier]
        queue.append(contentsOf: children.map {
            (element: $0, ancestorIdentifiers: childAncestors)
        })
    }
    return frames
}

/// Mounts the content offscreen and collects every labeled/identified
/// element's frame — same ritual and stability polling as
/// `hostedAccessibilityLabels(of:viewport:)` — additionally returning
/// the hosting view's screen rect (bottom-left origin — the same space AX
/// frames report) so tests can assert viewport containment instead of
/// only relative order/widths.
@MainActor
func hostedAccessibilityFramesAndWindow<Content: View>(
    of content: Content,
    viewport: CGSize
) -> (frames: [HostedAccessibilityElementFrameInfo], windowFrame: CGRect) {
    let hostingView = NSHostingView(rootView: AnyView(content))
    hostingView.frame = CGRect(origin: .zero, size: viewport)
    let window = NSWindow(
        contentRect: CGRect(origin: .zero, size: viewport),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    window.contentView = hostingView
    window.orderBack(nil)
    defer { window.orderOut(nil) }

    let restoreEnhancedUI = setEnhancedUserInterface()
    defer { restoreEnhancedUI() }

    hostingView.layoutSubtreeIfNeeded()
    hostingView.displayIfNeeded()

    func walk() -> [HostedAccessibilityElementFrameInfo] {
        walkElementFrames(roots: [hostingView, window])
    }

    let deadline = Date().addingTimeInterval(2)
    var frames = walk()
    var previousSignature: [String] = []
    while Date() < deadline {
        let signature = frames.map { "\($0.identifier)|\($0.label)|\($0.frame)" }
        if signature == previousSignature, !signature.isEmpty { break }
        previousSignature = signature
        RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        hostingView.layoutSubtreeIfNeeded()
        frames = walk()
    }
    // The hosting view's SCREEN rect: convert bounds to window coordinates
    // first (nil target), then window→screen — AppKit may place the window
    // at a non-zero screen origin, and AX frames are screen coordinates.
    let windowBounds = hostingView.convert(hostingView.bounds, to: nil)
    return (frames: frames, windowFrame: window.convertToScreen(windowBounds))
}

/// Reads AX frames from an already-mounted hosting view/window pair — used by
/// tests that own the NSWindow (real scroll/clip probes) and need frames in
/// the same screen coordinate space.
@MainActor
func hostedAccessibilityFrames(
    in window: NSWindow,
    hostingView: NSView
) -> [HostedAccessibilityElementFrameInfo] {
    let restoreEnhancedUI = setEnhancedUserInterface()
    defer { restoreEnhancedUI() }
    hostingView.layoutSubtreeIfNeeded()
    hostingView.displayIfNeeded()

    let deadline = Date().addingTimeInterval(2)
    var frames = walkElementFrames(roots: [hostingView, window])
    var previousSignature: [String] = []
    while Date() < deadline {
        let signature = frames.map { "\($0.identifier)|\($0.label)|\($0.frame)" }
        if signature == previousSignature, !signature.isEmpty { break }
        previousSignature = signature
        RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        hostingView.layoutSubtreeIfNeeded()
        frames = walkElementFrames(roots: [hostingView, window])
    }
    return frames
}

/// `accessibilityValue` implementations return a String (SwiftUI nodes) or an
/// NSNumber 0/1 (AppKit checkbox readback) — normalize both to text.
private func performAXValueString(_ object: NSObject) -> String? {
    let selector = NSSelectorFromString("accessibilityValue")
    guard object.responds(to: selector) else { return nil }
    let raw = object.perform(selector)?.takeUnretainedValue()
    if let string = raw as? String { return string }
    if let number = raw as? NSNumber { return number.stringValue }
    return nil
}

/// Reads a Bool-returning accessibility member (e.g. `isAccessibilitySelected`,
/// the `.isSelected` trait readback) through IMP dispatch — `NSObject.perform`
/// cannot transport a Bool return by value.
private func performAXBool(_ object: NSObject, _ selector: Selector) -> Bool? {
    guard object.responds(to: selector) else { return nil }
    typealias BoolIMP = @convention(c) (NSObject, Selector) -> Bool
    let imp = object.method(for: selector)
    return unsafeBitCast(imp, to: BoolIMP.self)(object, selector)
}

/// Sets `AXEnhancedUserInterface` on this process's application element —
/// SwiftUI materializes its accessibility subtree only for an enhanced-UI
/// client (what VoiceOver sets). Same-process call, no TCC needed.
/// Returns a closure restoring the prior value verbatim (neutral `false`
/// when none was set) so the probe leaks no global accessibility state.
///
/// Every AX status is classified: `.apiDisabled`/`.notImplemented` (the
/// xctest host cannot write the attribute — the informal-protocol walk
/// still sees SwiftUI's nodes there) and the read-side "unset" errors are
/// tolerated; anything unexpected is recorded as a test issue.
private func setEnhancedUserInterface() -> () -> Void {
    let application = AXUIElementCreateApplication(getpid())
    let attribute = "AXEnhancedUserInterface" as CFString
    var priorValue: CFTypeRef?
    switch AXUIElementCopyAttributeValue(application, attribute, &priorValue) {
    case .success:
        break
    case .noValue, .attributeUnsupported, .apiDisabled, .notImplemented:
        // No prior client state — the attribute reads as unset.
        priorValue = nil
    case let error:
        Issue.record("AXEnhancedUserInterface read failed: \(error.rawValue)")
        priorValue = nil
    }
    switch AXUIElementSetAttributeValue(application, attribute, kCFBooleanTrue) {
    case .success, .apiDisabled, .notImplemented:
        break
    case let error:
        Issue.record("AXEnhancedUserInterface enable failed: \(error.rawValue)")
    }
    return {
        switch AXUIElementSetAttributeValue(
            application,
            attribute,
            priorValue ?? kCFBooleanFalse
        ) {
        case .success, .apiDisabled, .notImplemented:
            break
        case let error:
            Issue.record("AXEnhancedUserInterface restore failed: \(error.rawValue)")
        }
    }
}

/// Breadth-first walk of the accessibility tree under `roots` — the queue
/// advances by index (not `popLast`), so parents dump before their children.
private func walkAccessibilityTree(roots: [Any]) -> HostedAccessibilityDump {
    var labels: [String] = []
    var nodeKinds: [String] = []
    var queue = roots
    var visited = Set<ObjectIdentifier>()
    var head = 0
    while head < queue.count {
        let element = queue[head]
        head += 1
        guard let object = element as? NSObject,
              visited.insert(ObjectIdentifier(object)).inserted else { continue }
        if shouldSkipAccessibilitySubtree(object) { continue }
        let label = performAXString(object, NSSelectorFromString("accessibilityLabel"))
        if let label, !label.isEmpty {
            labels.append(label)
        }
        var children = performAXList(object, NSSelectorFromString("accessibilityChildren")) ?? []
        children += performAXList(
            object, NSSelectorFromString("accessibilityChildrenInNavigationOrder")
        ) ?? []
        if let view = object as? NSView {
            children += view.subviews
        }
        nodeKinds.append("\(type(of: object))\(label.map { ":\($0)" } ?? "")")
        queue.append(contentsOf: children)
    }
    return HostedAccessibilityDump(labels: labels, nodeKinds: nodeKinds)
}

/// Presses `object` through the informal `accessibilityPerformPress` member
/// via IMP dispatch — `NSObject.perform` cannot transport the Bool return and
/// Swift protocol casts cannot duck-type an unadopted @objc protocol.
private func performAccessibilityPress(_ object: NSObject) -> Bool {
    typealias PressIMP = @convention(c) (NSObject, Selector) -> Bool
    let imp = object.method(for: accessibilityPressSelector)
    return unsafeBitCast(imp, to: PressIMP.self)(object, accessibilityPressSelector)
}

private let accessibilityPressSelector = NSSelectorFromString("accessibilityPerformPress")

/// Breadth-first walk (same queue discipline as `walkAccessibilityTree`) that
/// presses the first element whose label equals `targetLabel` and implements
/// the informal press member. Returns (found, accepted).
private func pressLabeledElement(
    roots: [Any],
    targetLabel: String
) -> (found: Bool, accepted: Bool) {
    var queue = roots
    var visited = Set<ObjectIdentifier>()
    var head = 0
    while head < queue.count {
        let element = queue[head]
        head += 1
        guard let object = element as? NSObject,
              visited.insert(ObjectIdentifier(object)).inserted else { continue }
        if shouldSkipAccessibilitySubtree(object) { continue }
        let label = performAXString(object, NSSelectorFromString("accessibilityLabel"))
        if label == targetLabel, object.responds(to: accessibilityPressSelector) {
            return (true, performAccessibilityPress(object))
        }
        var children = performAXList(object, NSSelectorFromString("accessibilityChildren")) ?? []
        children += performAXList(
            object, NSSelectorFromString("accessibilityChildrenInNavigationOrder")
        ) ?? []
        if let view = object as? NSView {
            children += view.subviews
        }
        queue.append(contentsOf: children)
    }
    return (false, false)
}

/// Breadth-first search for the first element labeled `targetLabel` with a
/// non-zero accessibility frame — the hit-geometry companion to
/// `pressLabeledElement` for controls that refuse AX press (dock buttons).
private func firstFrame(labeled targetLabel: String, roots: [Any]) -> CGRect? {
    var queue = roots
    var visited = Set<ObjectIdentifier>()
    var head = 0
    while head < queue.count {
        let element = queue[head]
        head += 1
        guard let object = element as? NSObject,
              visited.insert(ObjectIdentifier(object)).inserted else { continue }
        if shouldSkipAccessibilitySubtree(object) { continue }
        if performAXString(object, NSSelectorFromString("accessibilityLabel")) == targetLabel,
           let frame = performAXFrame(object), frame != .zero {
            return frame
        }
        var children = performAXList(object, NSSelectorFromString("accessibilityChildren")) ?? []
        children += performAXList(
            object, NSSelectorFromString("accessibilityChildrenInNavigationOrder")
        ) ?? []
        if let view = object as? NSView {
            children += view.subviews
        }
        queue.append(contentsOf: children)
    }
    return nil
}

/// Mounts `content` in an offscreen borderless window and runs `body` with it.
/// An accessibility press would bypass hit geometry entirely, so hit-region
/// proofs dispatch actual mouse events instead.
@MainActor
func withMountedWindow<Content: View>(
    of content: Content,
    viewport: CGSize,
    _ body: (NSWindow) throws -> Void
) throws {
    let hostingView = NSHostingView(rootView: AnyView(content))
    hostingView.frame = CGRect(origin: .zero, size: viewport)
    let window = NSWindow(
        contentRect: CGRect(origin: .zero, size: viewport),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    window.contentView = hostingView
    window.orderBack(nil)
    defer { window.orderOut(nil) }
    hostingView.layoutSubtreeIfNeeded()
    hostingView.displayIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    try body(window)
}

/// Dispatches a real mouse down+up at the WINDOW point (`NSEvent.mouseEvent`
/// takes window coordinates directly — no screen conversion) and pumps the
/// run loop so SwiftUI's button handling settles before assertions.
///
/// The mouse-up is delivered from whichever path reaches it first — a
/// main-queue block enqueued BEFORE the synchronous `sendEvent(mouseDown)`,
/// or inline right after it — guarded so it is sent exactly once. The inline
/// copy preserves the original semantics for controls whose mouseDown returns
/// immediately (SwiftUI buttons fire on a back-to-back down/up pair; an
/// intervening runloop pump lets the gesture lapse, so async-only delivery
/// lost those clicks). The enqueued copy rescues recipients whose mouseDown
/// blocks: `NSTextView.mouseDown` tracks in a nested event loop waiting for
/// the mouse-up, so the inline copy is unreachable while blocked inside the
/// first call — a permanent wedge on a headless runner with no real
/// pointing-device events to break the tracking loop (CI stall stack,
/// e55cd1bb watchdog: dispatchClick → NSTextView mouseDown →
/// _bellerophonTrackMouse… → nextEventMatchingMask, identical at 25 min
/// and 55 min). The tracking loop runs the runloop in event-tracking
/// mode (a common mode), which services the main queue, so the enqueued
/// block fires nested, delivers the up-event, and releases the tracking
/// loop. (Posting synthesis via
/// `NSApp.postEvent` / `CGEvent.postToPid` was tried first: posted events
/// never landed on these borderless, non-key hosted windows at all.)
@MainActor
func dispatchClick(at windowPoint: NSPoint, in window: NSWindow) {
    func makeEvent(_ type: NSEvent.EventType) -> NSEvent? {
        NSEvent.mouseEvent(
            with: type,
            location: windowPoint,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: type == .leftMouseUp ? 0 : 1
        )
    }

    guard let downEvent = makeEvent(.leftMouseDown) else {
        Issue.record("failed to synthesize leftMouseDown at \(windowPoint)")
        return
    }
    guard let upEvent = makeEvent(.leftMouseUp) else {
        Issue.record("failed to synthesize leftMouseUp at \(windowPoint)")
        return
    }

    var upSent = false
    DispatchQueue.main.async {
        guard !upSent else { return }
        upSent = true
        NSApp.sendEvent(upEvent)
    }
    NSApp.sendEvent(downEvent)
    if !upSent {
        upSent = true
        NSApp.sendEvent(upEvent)
    }
    RunLoop.current.run(until: Date().addingTimeInterval(0.2))
}
#endif
