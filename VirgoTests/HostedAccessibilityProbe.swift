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
            sheet.gameplayView.sheetMusicView(geometry: proxy)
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
    }

    /// Resizes the SAME live host (window content + hosting view) so SwiftUI
    /// re-renders live at the new size; callers observe via `labels()`.
    func resize(to size: CGSize) {
        window.setContentSize(size)
        hostingView.frame = CGRect(origin: .zero, size: size)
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
        let label = performAXString(object, NSSelectorFromString("accessibilityLabel"))
        if label == targetLabel {
            return HostedAccessibilityNodeInfo(
                label: label ?? "",
                role: performAXString(object, NSSelectorFromString("accessibilityRole")),
                value: performAXValueString(object)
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
#endif
