//
//  InputMappingEditor.swift
//  Virgo
//
//  What is going on in the list of Settings > Input: nothing, one chip listening, or one conflict.
//

import Combine
import SwiftUI
#if os(macOS)
import AppKit
#endif

@MainActor
final class InputMappingEditor: ObservableObject {
    enum Kind: Hashable { case key, pad }

    struct Chip: Hashable {
        let drum: DrumType
        let kind: Kind

        /// For VoiceOver, such as "Snare, key F" or "Snare, no pad".
        func label(_ mapping: Mapping?) -> String {
            "\(drum.displayName), " + (mapping?.spoken ?? (kind == .key ? "no key" : "no pad"))
        }
    }

    enum Mapping: Equatable {
        case key(String)
        case pad(UInt8)

        fileprivate var spoken: String {
            switch self {
            case .key(let name): return "key \(KeyName.spokenText(for: name))"
            case .pad(let note): return "pad \(note)"
            }
        }
    }

    struct Conflict: Equatable {
        let drum: DrumType
        let mapping: Mapping
        let owner: DrumType

        var message: String { message(KeyName.text) }
        fileprivate var spokenMessage: String { message(KeyName.spokenText) }

        private func message(_ keyText: (String) -> String) -> String {
            switch mapping {
            case .key(let name): return "\(keyText(name)) is already used by \(owner.displayName)."
            case .pad(let note): return "Pad \(note) is already used by \(owner.displayName)."
            }
        }
    }

    enum State: Equatable {
        case idle
        case listening(Chip)
        case conflict(Conflict)
    }

    @Published private(set) var state = State.idle

    private let settings: InputSettingsManager
    private let learnSession: MIDILearnSession
    private let keyEvents: KeyEventMonitoring
    private let announce: (String) -> Void
    private var keyMonitor: Any?
    private var changes: Set<AnyCancellable> = []

    init(
        settings: InputSettingsManager,
        learnSession: MIDILearnSession,
        keyEvents: KeyEventMonitoring,
        announce: @escaping (String) -> Void = { AccessibilityNotification.Announcement($0).post() }
    ) {
        self.settings = settings
        self.learnSession = learnSession
        self.keyEvents = keyEvents
        self.announce = announce
        learnSession.onTimeout = { [weak self] in
            self?.enter(.idle)
            announce("No pad was hit.")
        }
        // Another window can take the key away from the drum that has it.
        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.dropSettledConflict() }
            .store(in: &changes)
        #if os(macOS)
        NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)
            .sink { [weak self] in self?.windowResignedKey($0.object as? NSWindow) }
            .store(in: &changes)
        #endif
    }

    func mapping(of chip: Chip) -> Mapping? {
        switch chip.kind {
        case .key: return settings.getKeyBinding(for: chip.drum).map(Mapping.key)
        case .pad: return settings.getMidiMapping(for: chip.drum).map(Mapping.pad)
        }
    }

    // MARK: - Actions

    func tap(_ chip: Chip) {
        let wasListening = state == .listening(chip)
        enter(.idle)
        if wasListening { return }
        if chip.kind == .pad {
            learnSession.beginCapture(for: chip.drum)
            guard learnSession.isCapturing else { return }
        }
        enter(.listening(chip))
        announce("\(chip.kind == .key ? "Press a key" : "Hit a pad") for \(chip.drum.displayName)")
    }

    /// Clears the chip that is listening.
    func clear() {
        guard case .listening(let chip) = state else { return }
        enter(.idle)
        switch chip.kind {
        case .key: settings.removeKeyBinding(for: chip.drum)
        case .pad: settings.removeMidiMapping(for: chip.drum)
        }
        announce(chip.label(nil))
    }

    func replace() {
        guard case .conflict(let conflict) = state else { return }
        enter(.idle)
        save(conflict.mapping, for: conflict.drum)
    }

    /// Ends listening or a conflict, and keeps the mappings.
    func cancel() {
        enter(.idle)
    }

    func stopListening() {
        if case .listening = state { enter(.idle) }
    }

    // MARK: - Pads

    func receive(_ event: MIDINoteEvent, selectedSourceID: String?) {
        guard case .listening(let chip) = state,
              let capture = learnSession.consume(event, selectedSourceID: selectedSourceID) else { return }
        switch capture {
        case .saved(let note):
            enter(.idle)
            announce(chip.label(.pad(note)))
        case .inUse(let note, let owner):
            show(Conflict(drum: chip.drum, mapping: .pad(note), owner: owner))
        }
    }

    // MARK: - Keys

    #if os(macOS)
    /// The window the chip was tapped in. Only its keys count.
    private weak var window: NSWindow?

    /// Whether the event is used up. Anything else goes on to the app.
    private func handle(_ event: NSEvent) -> Bool {
        guard state != .idle, isOwn(event.window), !event.modifierFlags.contains(.command) else { return false }
        if event.keyCode == KeyName.escapeKeyCode {
            cancel()
            return true
        }
        guard case .listening(let chip) = state, chip.kind == .key else { return false }
        // Held down since before the tap.
        if event.isARepeat { return true }
        let name = KeyName.name(of: event)
        if let owner = settings.getKeyboardMappings()[name], owner != chip.drum {
            show(Conflict(drum: chip.drum, mapping: .key(name), owner: owner))
        } else {
            enter(.idle)
            save(.key(name), for: chip.drum)
        }
        return true
    }

    private func windowResignedKey(_ resigned: NSWindow?) {
        // Without a timeout it would take a key typed in another window later.
        if case .listening(let chip) = state, chip.kind == .key, isOwn(resigned) { enter(.idle) }
    }

    private func isOwn(_ other: NSWindow?) -> Bool {
        window == nil || other === window
    }
    #endif

    // MARK: - State

    /// The only place that changes the state, so the key monitor and the learn session always match it.
    private func enter(_ next: State) {
        if case .listening(let chip) = next, chip.kind == .pad {} else { learnSession.cancelCapture() }
        state = next
        if next == .idle {
            if let keyMonitor { keyEvents.removeLocalMonitor(keyMonitor) }
            keyMonitor = nil
        } else if keyMonitor == nil {
            #if os(macOS)
            window = NSApp?.keyWindow
            keyMonitor = keyEvents.installLocalMonitor { [weak self] event in
                guard let self, let event = event as? NSEvent else { return event }
                return MainActor.assumeIsolated { self.handle(event) } ? nil : event
            }
            #endif
        }
    }

    private func show(_ conflict: Conflict) {
        enter(.conflict(conflict))
        announce(conflict.spokenMessage)
    }

    /// Takes the mapping away from any other drum.
    private func save(_ mapping: Mapping, for drum: DrumType) {
        switch mapping {
        case .key(let name): settings.setKeyBinding(name, for: drum)
        case .pad(let note): settings.setMidiMapping(note, for: drum)
        }
        announce(Chip(drum: drum, kind: .key).label(mapping))
    }

    private func dropSettledConflict() {
        guard case .conflict(let conflict) = state else { return }
        let owner: DrumType?
        switch conflict.mapping {
        case .key(let name): owner = settings.getKeyboardMappings()[name]
        case .pad(let note): owner = settings.getMidiMappings()[note]
        }
        if owner != conflict.owner { enter(.idle) }
    }
}
