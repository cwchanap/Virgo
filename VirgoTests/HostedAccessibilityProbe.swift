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

/// Labels plus a diagnostic kind-per-node dump so an empty traversal says
/// *what* the tree exposed instead of a bare `[]`.
struct HostedAccessibilityDump {
    let labels: [String]
    /// Accessibility values; a plain SwiftUI `Text` carries its string here.
    let values: [String]
    let nodeKinds: [String]
}

/// Calls a no-arg accessibility selector returning a string, when the
/// object implements the informal protocol member.
func performAXString(_ object: NSObject, _ selector: Selector) -> String? {
    guard object.responds(to: selector) else { return nil }
    return object.perform(selector)?.takeUnretainedValue() as? String
}

/// Calls a no-arg accessibility selector returning an array, when the
/// object implements the informal protocol member.
func performAXList(_ object: NSObject, _ selector: Selector) -> [Any]? {
    guard object.responds(to: selector) else { return nil }
    return object.perform(selector)?.takeUnretainedValue() as? [Any]
}

/// Hidden platform subtrees must be skipped even though this probe walks raw
/// subviews as a materialization fallback: real accessibility traversal cannot
/// reach them through the platform tree.
func shouldSkipAccessibilitySubtree(_ object: NSObject) -> Bool {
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
    let identifier: String?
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
func labeledNodeInfo(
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
                help: performAXString(object, NSSelectorFromString("accessibilityHelp")),
                identifier: performAXString(object, NSSelectorFromString("accessibilityIdentifier"))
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
func performAXBool(_ object: NSObject, _ selector: Selector) -> Bool? {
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
func setEnhancedUserInterface() -> () -> Void {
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
func walkAccessibilityTree(roots: [Any]) -> HostedAccessibilityDump {
    var labels: [String] = []
    var values: [String] = []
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
        if let value = performAXValueString(object), !value.isEmpty {
            values.append(value)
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
    return HostedAccessibilityDump(labels: labels, values: values, nodeKinds: nodeKinds)
}

/// Presses `object` through the informal `accessibilityPerformPress` member
/// via IMP dispatch — `NSObject.perform` cannot transport the Bool return and
/// Swift protocol casts cannot duck-type an unadopted @objc protocol.
private func performAccessibilityPress(_ object: NSObject, _ selector: Selector) -> Bool {
    typealias PressIMP = @convention(c) (NSObject, Selector) -> Bool
    let imp = object.method(for: selector)
    return unsafeBitCast(imp, to: PressIMP.self)(object, selector)
}

let accessibilityPressSelector = NSSelectorFromString("accessibilityPerformPress")

/// Breadth-first walk (same queue discipline as `walkAccessibilityTree`) that
/// presses the first element whose label equals `targetLabel` and implements
/// the informal press member. Returns (found, accepted).
func pressLabeledElement(
    roots: [Any],
    targetLabel: String,
    selector: Selector = accessibilityPressSelector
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
        if label == targetLabel, object.responds(to: selector) {
            return (true, performAccessibilityPress(object, selector))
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
