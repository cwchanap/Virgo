//
//  HostedAccessibilityFramesProbe.swift
//  VirgoTests
//
//  AX frame walk and frame readback for hosted macOS accessibility probes.
//

import SwiftUI
import Foundation

#if os(macOS)
import AppKit

/// One accessibility element's frame (macOS screen coordinates,
/// bottom-left origin — larger maxY is higher) from the hosted tree —
/// the geometry probe for constrained-layout checks (fit/overlap
/// assertions that labels alone cannot make).
struct HostedAccessibilityElementFrameInfo {
    let identifier: String
    let label: String
    /// Plain SwiftUI text surfaces here, with an empty label.
    let value: String
    let frame: CGRect
    /// `isAccessibilityEnabled` — the macOS readback of the `.disabled` state.
    let isEnabled: Bool?
    /// `isAccessibilitySelected` — the macOS readback of the `.isSelected` trait.
    let isSelected: Bool?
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
func walkElementFrames(roots: [Any]) -> [HostedAccessibilityElementFrameInfo] {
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
        let value = performAXString(object, NSSelectorFromString("accessibilityValue")) ?? ""
        if !label.isEmpty || !identifier.isEmpty || !value.isEmpty,
           let frame = performAXFrame(object), frame != .zero {
            frames.append(
                HostedAccessibilityElementFrameInfo(
                    identifier: identifier,
                    label: label,
                    value: value,
                    frame: frame,
                    isEnabled: performAXBool(object, NSSelectorFromString("isAccessibilityEnabled")),
                    isSelected: performAXBool(object, NSSelectorFromString("isAccessibilitySelected")),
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

/// Breadth-first search for the first element labeled `targetLabel` with a
/// non-zero accessibility frame — the hit-geometry companion to
/// `pressLabeledElement` for controls that refuse AX press (dock buttons).
func firstFrame(labeled targetLabel: String, roots: [Any]) -> CGRect? {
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
#endif
