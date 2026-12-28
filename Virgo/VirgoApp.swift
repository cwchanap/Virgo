//
//  VirgoApp.swift
//  Virgo
//
//  Created by Chan Wai Chan on 29/6/2025.
//

import SwiftUI
import SwiftData
#if os(macOS)
import AppKit
#endif
#if canImport(UIKit)
import UIKit
#endif

@main
struct VirgoApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacSingleWindowDelegate.self) private var appDelegate
    #endif

    @StateObject private var sharedMetronome: MetronomeEngine
    @StateObject private var sharedMetronomeControls: MetronomeControls
    @StateObject private var sharedPracticeSettings = PracticeSettingsService()

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Song.self,
            Chart.self,
            Note.self,
            ChartControlEvent.self,
            ServerSong.self,
            ServerChart.self,
            ScoreRecord.self
        ])
        let modelConfiguration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            allowsSave: true
        )

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            Logger.debug("SwiftData container creation failed: \(error)")
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    init() {
        let metronome = MetronomeEngine()
        _sharedMetronome = StateObject(wrappedValue: metronome)
        _sharedMetronomeControls = StateObject(wrappedValue: MetronomeControls(metronome: metronome))
        AppFonts.registerAll()
        if VirgoAppLaunchBehavior.shouldDisableAnimations(arguments: ProcessInfo.processInfo.arguments) {
            #if canImport(UIKit)
            UIView.setAnimationsEnabled(false)
            #endif
        }
    }

    @ViewBuilder
    private var rootView: some View {
        // NOTE: Do not apply .appThemeRoot() or .preferredColorScheme() here.
        // Modifiers on the WindowGroup content root change the SwiftUI view-type
        // signature, which macOS uses as the window-restoration identifier. After
        // rapid launch/terminate cycles (UI tests), the changed signature causes
        // window state restoration to fail (window=0x0), leaving the app running
        // with no window. These modifiers are applied inside MainMenuView.body
        // instead, which keeps the WindowGroup content type stable.
        MainMenuView(metronomeControls: sharedMetronomeControls)
            .environmentObject(sharedMetronome)
            .environmentObject(sharedPracticeSettings)
    }

    var body: some Scene {
        #if os(macOS)
        WindowGroup {
            rootView
        }
        .modelContainer(sharedModelContainer)
        .commands {
            CommandGroup(replacing: .newItem) { }
        }
        #else
        WindowGroup {
            rootView
        }
        .modelContainer(sharedModelContainer)
        #endif
    }
}

#if os(macOS)
final class MacSingleWindowDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        DispatchQueue.main.async {
            self.closeRestoredDuplicateMainWindows()
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        closeRestoredDuplicateMainWindows()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if flag {
            // Existing window present: activate it ourselves and tell AppKit we handled it.
            sender.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
        }
        // When no windows are visible, defer to AppKit so SwiftUI's WindowGroup
        // creates a new one. File > New is intentionally disabled, so without this
        // the app would be left running with no window after the user closes the last one.
        return ReopenPolicy.shouldAppKitHandleReopen(hasVisibleWindows: flag)
    }

    private func closeRestoredDuplicateMainWindows() {
        let mainWindows = NSApp.windows.filter { window in
            window.canBecomeMain && window.isVisible && !(window is NSPanel)
        }

        for window in mainWindows.dropFirst() {
            window.close()
        }
    }
}
#endif
