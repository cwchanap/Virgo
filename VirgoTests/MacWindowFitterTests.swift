//
//  MacWindowFitterTests.swift
//  VirgoTests
//

#if os(macOS)
import AppKit
import Testing
@testable import Virgo

@Suite("macOS window fitter", .serialized)
@MainActor
struct MacWindowFitterTests {
    private func makeWindow(
        contentSize: NSSize,
        origin: NSPoint = .zero,
        styleMask: NSWindow.StyleMask = [.titled, .resizable, .closable, .miniaturizable]
    ) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: origin, size: contentSize),
            styleMask: styleMask,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        return window
    }

    @Test("normal display keeps the 1024x540 content minimum and fits the window")
    func normalDisplayKeepsMinimum() {
        let window = makeWindow(contentSize: NSSize(width: 900, height: 450))
        let visible = NSRect(x: 0, y: 0, width: 1440, height: 900)
        MacWindowFitter.fit(window: window, visible: visible)
        #expect(window.contentMinSize == NSSize(width: 1024, height: 540))
        let minimumFrame = window.frameRect(
            forContentRect: NSRect(x: 0, y: 0, width: 1024, height: 540)
        )
        #expect(window.frame.width >= minimumFrame.width - 0.5)
        #expect(window.frame.height >= minimumFrame.height - 0.5)
        assertFrame(window.frame, inside: visible)
    }

    @Test("smaller visible area caps the content minimum and the fitted frame")
    func smallerVisibleAreaCapsMinimum() {
        let window = makeWindow(
            contentSize: NSSize(width: 1400, height: 800),
            origin: NSPoint(x: 100, y: 100)
        )
        let visible = NSRect(x: 0, y: 0, width: 800, height: 500)
        MacWindowFitter.fit(window: window, visible: visible)
        #expect(window.contentMinSize.width <= visible.width)
        #expect(window.contentMinSize.height <= visible.height)
        assertFrame(window.frame, inside: visible)
    }

    @Test("borderless windows are left at their requested viewport")
    func borderlessWindowUntouched() {
        let frame = NSRect(x: 10, y: 20, width: 320, height: 240)
        let window = makeWindow(
            contentSize: frame.size,
            origin: frame.origin,
            styleMask: [.borderless]
        )
        MacWindowFitter.fit(window: window, visible: NSRect(x: 0, y: 0, width: 1280, height: 832))
        #expect(window.frame == frame)
    }

    @Test("fullscreen windows are left untouched")
    func fullscreenWindowUntouched() {
        let window = makeWindow(
            contentSize: NSSize(width: 320, height: 240),
            origin: NSPoint(x: 10, y: 20),
            styleMask: [.titled, .resizable, .closable, .miniaturizable, .fullScreen]
        )
        let initialFrame = window.frame
        MacWindowFitter.fit(window: window, visible: NSRect(x: 0, y: 0, width: 1280, height: 832))
        #expect(window.frame == initialFrame)
    }

    private func assertFrame(_ frame: NSRect, inside visible: NSRect) {
        #expect(frame.minX >= visible.minX - 0.5)
        #expect(frame.maxX <= visible.maxX + 0.5)
        #expect(frame.minY >= visible.minY - 0.5)
        #expect(frame.maxY <= visible.maxY + 0.5)
    }
}
#endif
