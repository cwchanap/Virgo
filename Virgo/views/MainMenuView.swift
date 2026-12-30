//
//  MainMenuView.swift
//  Virgo
//
//  Created by Chan Wai Chan on 29/6/2025.
//

import SwiftUI
import SwiftData
#if os(macOS)
import AppKit
#endif

struct MainMenuView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var sharedMetronome: MetronomeEngine
    @AppStorage(AppearanceMode.storageKey) private var appearanceMode: AppearanceMode = .system

    /// One-way entry for the lifetime of this menu instance: once Start is
    /// tapped the menu subtree is replaced (not pushed over), so there is no
    /// route back to it and no outer NavigationStack for destination detail
    /// pushes to retarget.
    @State private var started = false

    private let metronomeControls: MetronomeControls

    /// - Parameter metronomeControls: The app's only one, shared by its windows. It comes in here and not
    ///   through a modifier in VirgoApp, which would change the WindowGroup content type (see `body`).
    init(metronomeControls: MetronomeControls) {
        self.metronomeControls = metronomeControls
    }

    var body: some View {
        // The model container applied at the WindowGroup in VirgoApp encloses
        // this whole group, so both branches share the one stable context.
        // `.appThemeRoot()`/`.preferredColorScheme(...)` live here (inside
        // MainMenuView.body) rather than on the WindowGroup content root in
        // VirgoApp to keep the WindowGroup content type signature stable:
        // modifiers there change the SwiftUI view-type signature macOS uses
        // for window state restoration, causing window=0x0 failures after
        // rapid launch/terminate cycles (UI tests). Descendants inside this
        // group — including the Toybox start screen and ContentView — receive
        // the effective scheme from `.preferredColorScheme(...)`.
        Group {
            if started {
                ContentView()
                    .environmentObject(metronomeControls)
            } else {
                ToyboxStartScreen(
                    onStart: { started = true },
                    onClearDatabase: clearDatabase
                )
            }
        }
        .appThemeRoot()
        .preferredColorScheme(appearanceMode.preferredColorScheme)
        #if os(macOS)
        .background(MacWindowFitter())
        #endif
    }

    private func clearDatabase() {
        do {
            // Delete all existing Song records (and related charts/notes via cascade)
            try modelContext.delete(model: Song.self)
            try modelContext.save()
            Logger.database("Database cleared successfully")
        } catch {
            Logger.databaseError(error)
        }
    }
}

/// The Toybox Start screen. Lives inside MainMenuView's appearance modifiers,
/// so `@Environment(\.colorScheme)` here is the effective scheme and
/// `ToyboxTheme.resolve(...)` matches what `.preferredColorScheme` applied.
private struct ToyboxStartScreen: View {
    @Environment(\.colorScheme) private var colorScheme

    let onStart: () -> Void
    let onClearDatabase: () -> Void

    @State private var showingDebugAlert = false

    /// Symmetric spacer minimums reserving the Debug footer's space
    /// (34pt gap + 44pt target + 16pt bottom padding); 0 in Release,
    /// where there is no footer to reserve clearance for.
    private static var debugFooterReserve: CGFloat {
        #if DEBUG
        94
        #else
        0
        #endif
    }

    /// Reference-board placement at 1280×832, normalized by scaling both axes
    /// by the same factor (see `body`) so the rings stay circular.
    private struct RingPlacement {
        let tint: ToyboxCandy
        let left: CGFloat
        let top: CGFloat
        let diameter: CGFloat
    }

    private static let rings: [RingPlacement] = [
        RingPlacement(tint: .sky, left: -70, top: -80, diameter: 300),
        RingPlacement(tint: .tomato, left: 1010, top: -110, diameter: 360),
        RingPlacement(tint: .mint, left: -120, top: 560, diameter: 380),
        RingPlacement(tint: .grape, left: 1060, top: 540, diameter: 250),
        RingPlacement(tint: .pink, left: 860, top: 640, diameter: 130),
        RingPlacement(tint: .sun, left: 330, top: 110, diameter: 96)
    ]

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        GeometryReader { geometry in
            // Fit smaller windows by scaling the decorative ring group and the
            // hero wordmark down from the 1280×832 board; the intro scrolls
            // vertically before any control is clipped.
            let scale = min(geometry.size.width / 1280, geometry.size.height / 832)
            let heroScale = min(1, scale)
            ZStack {
                decorativeRingLayer(scale: scale)

                // The intro (eyebrow → hero → tagline → pill) is centered
                // by two EQUAL spacers in its own stack; the Debug footer
                // is an overlay in the bottom spacer's space, NOT a stack
                // child after the second spacer (that pushed the intro
                // ~47pt above center in Debug). Both spacers carry a
                // symmetric minimum clearance (gap + 44pt target + 16pt
                // bottom padding) in Debug: when the viewport is too
                // short for both minimums the content grows past it and
                // scrolls (footer overlay pinned to the content bottom),
                // instead of overlapping the pill. Release reserve is 0.
                ScrollView {
                    ZStack(alignment: .bottom) {
                        VStack(spacing: 34) {
                            Spacer(minLength: Self.debugFooterReserve)

                            Text("Drum practice for iPad and Mac")
                                .toyboxUppercaseLabel(
                                    ToyboxType.rubik(13, weight: .extraBold),
                                    tracking: 0.91
                                )
                                .foregroundStyle(theme.mutedText)
                                .frame(minHeight: 36)
                                .accessibilityIdentifier("eyebrowText")

                            // Layout-scaled (not scaleEffect): the sticker itself
                            // shrinks on narrow windows and grows past its minimum
                            // height at large Dynamic Type sizes instead of
                            // overlapping the eyebrow/tagline.
                            ToyboxSticker.virgoHero(scale: heroScale)
                                .accessibilityIdentifier("logoText")

                            Text("Read the notes. Hit the drums. Get a score.")
                                .font(ToyboxType.rubik(22, weight: .bold))
                                .foregroundStyle(theme.ink)
                                .multilineTextAlignment(.center)
                                .accessibilityIdentifier("subtitleText")

                            startButton

                            Spacer(minLength: Self.debugFooterReserve)
                        }
                        // Padding INSIDE the max-width frame, and adaptive: at
                        // 320pt wide the fixed 24pt padding plus the 300pt pill
                        // (348pt) would overflow the viewport and clip the pill.
                        .padding(.horizontal, min(24, max(8, (geometry.size.width - 300) / 2)))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: geometry.size.height)

                        #if DEBUG
                        ToyboxDestructiveButton(
                            "Clear database (debug)",
                            systemImage: nil
                        ) {
                            showingDebugAlert = true
                        }
                        .padding(.bottom, 16)
                        #endif
                    }
                }
            }
            .toyboxConfirmation(
                isPresented: $showingDebugAlert,
                title: "Clear Database",
                message: "This will delete all local songs and their charts and scores. This action cannot be undone.",
                confirmLabel: "Clear",
                isCompactWidth: SongsLayoutMode.forWidth(geometry.size.width) == .rows,
                onConfirm: onClearDatabase
            )
        }
        .toyboxSurface()
    }

    /// Upright 300×84 ink pill (radius = half the 84pt height), 8pt hard shadow
    /// consumed on press via `ToyboxInkPillButtonStyle`. The 32pt play symbol
    /// and 30pt extra-bold title set their fonts on the label itself, which
    /// overrides the style's default button font for these elements only.
    private var startButton: some View {
        Button(action: onStart) {
            HStack(spacing: 12) {
                Image(systemName: "play.fill")
                    .font(.system(size: 32, weight: .bold))
                Text("Start")
                    .font(ToyboxType.rubik(30, weight: .extraBold))
            }
        }
        .buttonStyle(
            ToyboxInkPillButtonStyle(
                minWidth: 300,
                minHeight: 84,
                shadowOffset: ToyboxMetrics.confirmShadow
            )
        )
        .accessibilityIdentifier("startButton")
    }

    private func decorativeRingLayer(scale: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Self.rings, id: \.tint) { ring in
                ToyboxDrumRing(tint: ring.tint, decorativeDiameter: ring.diameter * scale)
                    .offset(x: ring.left * scale, y: ring.top * scale)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
    }
}

#if os(macOS)
/// Fits the app's titled window so SwiftUI's 900×450 default clips neither
/// the Toybox Start pill nor the dock, while leaving offscreen hosted views
/// (borderless test windows) at their requested viewport size.
struct MacWindowFitter: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { FitterView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    static func fit(window: NSWindow, visible: NSRect) {
        guard window.styleMask.contains(.titled), !window.styleMask.contains(.fullScreen) else { return }
        let desiredContent = NSSize(width: 1024, height: 540)
        let desiredFrame = window.frameRect(
            forContentRect: NSRect(origin: .zero, size: desiredContent)
        )
        let minFrameSize = NSSize(
            width: min(desiredFrame.width, visible.width),
            height: min(desiredFrame.height, visible.height)
        )
        window.contentMinSize = window.contentRect(
            forFrameRect: NSRect(origin: .zero, size: minFrameSize)
        ).size
        var frame = window.frame
        frame.size.width = max(minFrameSize.width, min(frame.width, visible.width))
        frame.size.height = max(minFrameSize.height, min(frame.height, visible.height))
        frame.origin.x = max(visible.minX, min(frame.minX, visible.maxX - frame.width))
        frame.origin.y = max(visible.minY, min(frame.minY, visible.maxY - frame.height))
        if frame != window.frame {
            window.setFrame(frame, display: true)
        }
    }

    private final class FitterView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, window.styleMask.contains(.titled) else { return }
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window, self.window === window else { return }
                guard let screen = window.screen ?? NSScreen.main else { return }
                MacWindowFitter.fit(window: window, visible: screen.visibleFrame)
            }
        }
    }
}
#endif

#Preview {
    let metronome = MetronomeEngine()
    MainMenuView(metronomeControls: MetronomeControls(metronome: metronome))
        .environmentObject(metronome)
}
