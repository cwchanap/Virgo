//
//  MIDISourceBar.swift
//  Virgo
//
//  Settings > Input: the chosen MIDI source and its last hit.
//

import SwiftUI

/// The only view that observes hits, so that playing a kit does not redraw the list.
struct MIDISourceBar: View {
    @Environment(\.colorScheme) private var colorScheme

    @ObservedObject var registry: MIDIDeviceRegistry
    @ObservedObject var diagnostics: MIDIDiagnosticsStore
    let hasKeys: Bool
    /// The ID of the source, or nil for none.
    let onSelect: (String?) -> Void

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    private var selectedID: String? { registry.selectedSourceID }
    private var isMissing: Bool { selectedID != nil && !registry.isSelectedSourceAvailable }

    private var title: String {
        if let selectedID { return registry.displayName(for: selectedID) }
        return registry.sources.isEmpty ? "No MIDI device" : "Choose a source"
    }

    private var hit: MIDIDiagnosticSnapshot? {
        guard let hit = diagnostics.lastEvent, !isMissing, selectedID == nil || hit.sourceID == selectedID else {
            return nil
        }
        return hit
    }

    private var hint: String {
        if isMissing { return hasKeys ? "Not connected. Keys still work." : "Not connected." }
        if selectedID != nil { return "No MIDI activity yet" }
        return registry.sources.isEmpty ? "Connect one to set pads." : "Needed to set pads."
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ToyboxMIDIIcon(size: 20)
                .foregroundStyle(isMissing ? theme.textOnCandy : theme.ink)
                .frame(height: ToyboxMetrics.minTouchTarget)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    picker
                    Spacer(minLength: 0)
                    activity.fixedSize()
                }
                .frame(minHeight: ToyboxMetrics.minTouchTarget)
                VStack(alignment: .leading, spacing: 8) {
                    picker
                    activity
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .background(
            isMissing ? theme.alert : theme.neutralChip, in: RoundedRectangle(cornerRadius: 20, style: .circular)
        )
    }

    private var picker: some View {
        Menu {
            Picker("MIDI source", selection: Binding(get: { selectedID }, set: onSelect)) {
                Text("None").tag(String?.none)
                if let selectedID, !registry.sources.contains(where: { $0.id == selectedID }) {
                    Text(title).tag(String?.some(selectedID))
                }
                ForEach(registry.sources) { source in
                    Text(source.displayName).tag(String?.some(source.id))
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 8) {
                if isMissing {
                    Image(systemName: "exclamationmark.triangle")
                }
                Text(title).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold))
            }
            .font(ToyboxType.bodyStrong)
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 18)
            .frame(minHeight: ToyboxMetrics.minTouchTarget)
            .toyboxSlab(
                cornerRadius: ToyboxMetrics.minTouchTarget / 2, shadowOffset: ToyboxMetrics.noShadow
            )
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        // Else its text and its arrow are two elements without a label.
        .accessibilityElement(children: .combine)
        .accessibilityLabel("MIDI source")
        .accessibilityValue(isMissing ? "\(title), not connected" : title)
        .accessibilityIdentifier("inputSource")
    }

    @ViewBuilder
    private var activity: some View {
        if let hit {
            HStack(spacing: 10) {
                HitDot(hitCount: diagnostics.hitCount)
                HStack(spacing: 6) {
                    ToyboxPadIcon()
                    Text(verbatim: "\(hit.note)").fixedSize()
                }
                Group {
                    Text(verbatim: "vel \(hit.velocity)")
                    Text(verbatim: "ch \(hit.channel + 1)")
                }
                .foregroundStyle(theme.mutedText)
            }
            .font(ToyboxType.rubik(14, weight: .extraBold).monospacedDigit())
            .foregroundStyle(theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .background(theme.card, in: RoundedRectangle(cornerRadius: ToyboxMetrics.chipRadius, style: .circular))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Last hit: pad \(hit.note), velocity \(hit.velocity), channel \(hit.channel + 1)")
            .accessibilityIdentifier("inputLastHit")
        } else {
            Text(hint)
                .font(isMissing ? ToyboxType.rubik(15, weight: .bold) : ToyboxType.body)
                .foregroundStyle(isMissing ? theme.textOnCandy : theme.mutedText)
        }
    }
}

private struct HitDot: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let hitCount: Int

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        Circle()
            .fill(theme.progress)
            .strokeBorder(theme.outline, lineWidth: 2)
            .frame(width: 16, height: 16)
            .phaseAnimator([1, 1.4], trigger: reduceMotion ? 0 : hitCount) { dot, scale in
                dot.scaleEffect(scale)
            } animation: { _ in
                .easeOut(duration: 0.1)
            }
    }
}

#if DEBUG
private struct MIDISourceBarStates: View {
    private struct Sources: MIDISourceProviding {
        let sources: [MIDISourceDescriptor]
        func currentSources() -> [MIDISourceDescriptor] { sources }
    }

    private func bar(chosen: Bool, connected: Bool, hit: Bool = false) -> some View {
        // Stores of their own, because choosing the kit is saved.
        let store = UserDefaults(suiteName: "MIDISourceBarPreview-\(chosen)")
        let settings = InputSettingsManager(userDefaults: store ?? .standard)
        let kit = MIDISourceDescriptor(id: "kit", displayName: "USB MIDI drum kit", isConnected: true)
        let registry = MIDIDeviceRegistry(
            settingsManager: settings, sourceProvider: Sources(sources: connected ? [kit] : [])
        )
        registry.refreshSources()
        if chosen { registry.selectSource(kit) }
        let diagnostics = MIDIDiagnosticsStore()
        if hit {
            diagnostics.record(
                event: MIDINoteEvent(sourceID: "kit", channel: 9, note: 38, velocity: 96, hostTime: 0),
                mappedDrumType: .snare, sourceDisplayName: kit.displayName
            )
        }
        return MIDISourceBar(registry: registry, diagnostics: diagnostics, hasKeys: true, onSelect: { _ in })
    }

    var body: some View {
        VStack(spacing: 8) {
            bar(chosen: false, connected: false)
            bar(chosen: false, connected: true)
            bar(chosen: true, connected: true)
            bar(chosen: true, connected: true, hit: true)
            bar(chosen: true, connected: true, hit: true).frame(width: 288)
            bar(chosen: true, connected: false)
        }
        .frame(width: 650)
        .padding()
        .toyboxSurface()
    }
}

#Preview("MIDI source bar, Light") { MIDISourceBarStates().preferredColorScheme(.light) }
#Preview("MIDI source bar, Dark") { MIDISourceBarStates().preferredColorScheme(.dark) }
#endif
