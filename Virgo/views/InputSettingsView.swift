//
//  InputSettingsView.swift
//  Virgo
//
//  Settings > Input: the MIDI source, and the key and the pad of each drum.
//

import SwiftUI
#if os(macOS)
import AppKit
#endif

private struct IsDestinationActiveKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// Whether the hosting shell slot is the active destination. Defaults to
    /// true outside the shell; `ToyboxAppShell` sets it per retained slot.
    var isDestinationActive: Bool {
        get { self[IsDestinationActiveKey.self] }
        set { self[IsDestinationActiveKey.self] = newValue }
    }
}

/// Seam over the macOS local-key-event monitor so tests can prove the
/// key-capture monitor is installed and removed (with the exact token)
/// without touching real event dispatch. Handler/token are untyped so
/// the seam compiles on iOS too (never installed there); the system
/// implementation casts back to `NSEvent`.
protocol KeyEventMonitoring: AnyObject {
    @discardableResult
    func installLocalMonitor(handler: @escaping (Any) -> Any?) -> Any?
    func removeLocalMonitor(_ monitor: Any)
}

final class SystemKeyEventMonitor: KeyEventMonitoring {
    func installLocalMonitor(handler: @escaping (Any) -> Any?) -> Any? {
        #if os(macOS)
        return NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handler(event) as? NSEvent
        }
        #else
        return nil
        #endif
    }

    func removeLocalMonitor(_ monitor: Any) {
        #if os(macOS)
        NSEvent.removeMonitor(monitor)
        #endif
    }
}

struct InputSettingsView: View {
    #if os(macOS)
    nonisolated static let platformHasKeys = true
    #else
    /// Nothing in the iPad app hears a key.
    nonisolated static let platformHasKeys = false
    #endif

    @StateObject private var settings: InputSettingsManager
    @StateObject private var registry: MIDIDeviceRegistry
    @StateObject private var editor: InputMappingEditor
    @StateObject private var previewMonitor: MIDIPreviewMonitor
    /// Not observed here: only the source bar redraws on a hit.
    @State private var diagnostics: MIDIDiagnosticsStore
    @State private var asksToReset = false
    @State private var appeared = false
    @State private var isMonitoringActive = false
    @Environment(\.isDestinationActive) private var isDestinationActive
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Gates only listener operations (source-change / packet listeners);
    /// transient-state cleanup always runs. Defaults off in unit/UI tests;
    /// tests opt in only with fake listeners.
    let monitorsHardware: Bool

    private let layout: SettingsLayout
    private let hasKeys: Bool
    private let onBack: () -> Void

    @MainActor
    init(
        layout: SettingsLayout,
        userDefaults: UserDefaults = .standard,
        onBack: @escaping () -> Void,
        settingsManager: InputSettingsManager? = nil,
        midiDeviceRegistry: MIDIDeviceRegistry? = nil,
        midiDiagnosticsStore: MIDIDiagnosticsStore? = nil,
        midiPreviewMonitor: MIDIPreviewMonitor? = nil,
        editor: InputMappingEditor? = nil,
        hasKeys: Bool = Self.platformHasKeys,
        monitorsHardware: Bool = !TestEnvironment.isRunningTests &&
            !ProcessInfo.processInfo.arguments.contains(LaunchArguments.uiTesting)
    ) {
        self.layout = layout
        self.onBack = onBack
        self.hasKeys = hasKeys
        self.monitorsHardware = monitorsHardware
        let settings = settingsManager ?? InputSettingsManager(userDefaults: userDefaults)
        let registry = midiDeviceRegistry ?? MIDIDeviceRegistry(settingsManager: settings)
        let diagnostics = midiDiagnosticsStore ?? MIDIDiagnosticsStore()
        _settings = StateObject(wrappedValue: settings)
        _registry = StateObject(wrappedValue: registry)
        _diagnostics = State(initialValue: diagnostics)
        _previewMonitor = StateObject(
            wrappedValue: midiPreviewMonitor
                ?? MIDIPreviewMonitor(diagnosticsStore: diagnostics, settingsManager: settings)
        )
        _editor = StateObject(
            wrappedValue: editor ?? InputMappingEditor(
                settings: settings,
                learnSession: MIDILearnSession(
                    settingsManager: settings,
                    isSelectedSourceAvailable: { registry.isSelectedSourceAvailable }
                ),
                keyEvents: SystemKeyEventMonitor()
            )
        )
    }

    private var connectedSourceID: String? {
        registry.isSelectedSourceAvailable ? registry.selectedSourceID : nil
    }

    var body: some View {
        ScrollViewReader { scroll in
            SettingsPanel(
                title: "Input",
                subtitle: hasKeys ? "Tap a chip, then press a key or hit a pad." : "Tap a chip, then hit a pad.",
                layout: layout,
                onBack: onBack,
                banner: EmptyView?.none,
                accessory: {
                    SettingsResetButton(layout: layout) {
                        editor.cancel()
                        asksToReset = true
                    }
                    .accessibilityIdentifier("inputReset")
                },
                content: { content.dynamicTypeSize(...DynamicTypeSize.xxxLarge) }
            )
            .onChange(of: editor.state) { _, state in
                guard case .conflict = state else { return }
                // After the strip is laid out.
                Task { @MainActor in
                    withAnimation(reduceMotion ? nil : .default) { scroll.scrollTo(InputMappingRow.conflictID) }
                }
            }
        }
        .toyboxConfirmation(
            isPresented: $asksToReset,
            title: "Reset all mappings?",
            message: "Every \(hasKeys ? "key and pad" : "pad") goes back to its default.",
            confirmLabel: "Reset",
            confirmSystemImage: "arrow.clockwise",
            isCompactWidth: !layout.isSplit,
            confirmAccessibilityIdentifier: "inputResetConfirm",
            cancelAccessibilityIdentifier: "inputResetCancel",
            onConfirm: settings.resetToDefaults
        )
        .onAppear {
            appeared = true
            previewMonitor.onEvent = { [editor, registry] event in
                editor.receive(event, selectedSourceID: registry.selectedSourceID)
            }
        }
        .onChange(of: appeared && isDestinationActive, initial: true) { _, effectiveIsActive in
            reconcileMonitoring(effectiveIsActive)
        }
        .onDisappear {
            // A closed detail may not render another change — deactivate now.
            appeared = false
            reconcileMonitoring(false)
        }
        .onChange(of: connectedSourceID) { old, _ in
            if old != nil { editor.stopListening() }
        }
        // Chosen in another window.
        .onChange(of: settings.getSelectedMIDISource()?.id) { registry.refreshSources() }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        MIDISourceBar(registry: registry, diagnostics: diagnostics, hasKeys: hasKeys, onSelect: selectSource)
        VStack(spacing: 8) {
            HStack(spacing: SettingsLayout.inputColumnSpacing) {
                ForEach(0..<layout.inputColumns, id: \.self) { _ in
                    InputColumnHeadings(rowWidth: layout.inputRowWidth, hasKeys: hasKeys)
                }
            }
            let drums = DrumType.allCases.sorted { $0.sortOrder < $1.sortOrder }
            ForEach(Array(stride(from: 0, to: drums.count, by: layout.inputColumns)), id: \.self) { start in
                // The row beside a conflict keeps its height.
                HStack(alignment: .top, spacing: SettingsLayout.inputColumnSpacing) {
                    ForEach(drums[start..<min(start + layout.inputColumns, drums.count)], id: \.self, content: row)
                }
            }
        }
    }

    private func row(_ drum: DrumType) -> some View {
        InputMappingRow(
            drum: drum,
            width: layout.inputRowWidth,
            key: editor.mapping(of: .init(drum: drum, kind: .key)),
            pad: editor.mapping(of: .init(drum: drum, kind: .pad)),
            state: editor.state,
            hasKeys: hasKeys,
            hasSource: registry.isSelectedSourceAvailable,
            actions: .init(tap: editor.tap, clear: editor.clear, replace: editor.replace, cancel: editor.cancel)
        )
    }

    private func selectSource(_ id: String?) {
        editor.stopListening()
        if let source = registry.sources.first(where: { $0.id == id }) {
            registry.selectSource(source)
        } else if id == nil {
            settings.clearSelectedMIDISource()
            registry.refreshSources()
        }
    }

    // MARK: - Destination Activation

    /// Guarded transition: each effective activation starts once, each exit
    /// stops once — repeated notifications and pop-while-inactive are no-ops.
    private func reconcileMonitoring(_ effectiveIsActive: Bool) {
        guard effectiveIsActive != isMonitoringActive else { return }
        isMonitoringActive = effectiveIsActive
        if effectiveIsActive {
            startMonitoring()
        } else {
            stopMonitoring()
        }
    }

    private func startMonitoring() {
        if monitorsHardware {
            // startMonitoring() refreshes sources itself.
            registry.startMonitoring()
            previewMonitor.start()
        } else {
            registry.refreshSources()
        }
    }

    private func stopMonitoring() {
        // Transient-state cleanup is never gated by monitorsHardware.
        editor.cancel()
        if monitorsHardware {
            previewMonitor.stop()
            registry.stopMonitoring()
        }
    }
}

#if DEBUG
#Preview("Input, Light") {
    InputSettingsView(layout: SettingsLayout(size: CGSize(width: 1280, height: 744))) {}
        .frame(width: 846)
        .padding()
        .toyboxSurface()
        .preferredColorScheme(.light)
}

#Preview("Input, Dark") {
    InputSettingsView(layout: SettingsLayout(size: CGSize(width: 1280, height: 744))) {}
        .frame(width: 846)
        .padding()
        .toyboxSurface()
        .preferredColorScheme(.dark)
}
#endif
