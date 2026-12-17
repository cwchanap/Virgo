// Virgo/design/Toybox/ToyboxKeptMountedModifier.swift
import SwiftUI
#if os(macOS)
import AppKit
#endif

/// The shared hide-but-keep layer: the view stays MOUNTED (state, scroll
/// position and any pushed detail inside it survive) while a hidden slot is
/// invisible, non-interactive, absent from the accessibility tree and
/// disabled. Extracted from `ToyboxListDetailFrame`'s list layer so the
/// frame and `ToyboxAppShell` share one retention rule. Focus
/// resignation deliberately stays out — it is shell-specific.
struct ToyboxKeptMountedModifier: ViewModifier {
    let isHidden: Bool

    func body(content: Content) -> some View {
        #if os(macOS)
        KeptMountedPlatformHost(
            content: content
                .opacity(isHidden ? 0 : 1)
                .allowsHitTesting(!isHidden)
                .accessibilityHidden(isHidden)
                .disabled(isHidden),
            isHidden: isHidden
        )
        #else
        content
            .opacity(isHidden ? 0 : 1)
            .allowsHitTesting(!isHidden)
            .accessibilityHidden(isHidden)
            .disabled(isHidden)
        #endif
    }
}

#if os(macOS)
protocol AccessibilitySubtreeHiding: AnyObject {
    var hidesAccessibilitySubtree: Bool { get }
}

/// AppKit-backed controls vend their own accessibility elements, so SwiftUI's
/// accessibility modifiers cannot remove a hidden slot's scroll/navigation
/// subtree on macOS. The hosting view stays visible to layout (preserving
/// scroll geometry) but vends no accessibility children or hit while hidden.
private final class KeptMountedHostingView<Content: View>: NSHostingView<Content>, AccessibilitySubtreeHiding {
    var hidesAccessibilitySubtree = false

    override func accessibilityChildren() -> [Any]? {
        hidesAccessibilitySubtree ? [] : super.accessibilityChildren()
    }

    override func accessibilityHitTest(_ point: NSPoint) -> Any? {
        hidesAccessibilitySubtree ? nil : super.accessibilityHitTest(point)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        hidesAccessibilitySubtree ? nil : super.hitTest(point)
    }
}

private struct KeptMountedPlatformHost<Content: View>: NSViewRepresentable {
    let content: Content
    let isHidden: Bool

    func makeNSView(context: Context) -> KeptMountedHostingView<Content> {
        let hostingView = KeptMountedHostingView(rootView: content)
        hostingView.hidesAccessibilitySubtree = isHidden
        return hostingView
    }

    func updateNSView(_ hostingView: KeptMountedHostingView<Content>, context: Context) {
        hostingView.rootView = content
        hostingView.hidesAccessibilitySubtree = isHidden
    }
}
#endif

extension View {
    /// Hides a still-mounted view (the platform subtree on macOS, plus opacity /
    /// hit testing / accessibility / disabled) without unmounting it — never use
    /// this to imply the view disappeared.
    func toyboxKeptMounted(isHidden: Bool) -> some View {
        modifier(ToyboxKeptMountedModifier(isHidden: isHidden))
    }
}
