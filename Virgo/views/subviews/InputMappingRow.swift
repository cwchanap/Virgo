//
//  InputMappingRow.swift
//  Virgo
//
//  Settings > Input: one drum with its key and its pad.
//

import SwiftUI

struct InputMappingRow: View {
    typealias Chip = InputMappingEditor.Chip
    typealias Mapping = InputMappingEditor.Mapping

    struct Actions {
        var tap: (Chip) -> Void = { _ in }
        var clear: () -> Void = {}
        var replace: () -> Void = {}
        var cancel: () -> Void = {}
    }

    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    let drum: DrumType
    let width: CGFloat
    var key: Mapping?
    var pad: Mapping?
    var state = InputMappingEditor.State.idle
    /// Off on iPad, where nothing hears a key.
    var hasKeys = true
    /// Whether a pad can be heard.
    var hasSource = true
    var actions = Actions()

    private var theme: ToyboxTheme { ToyboxTheme.resolve(colorScheme) }

    /// To scroll to. There is never more than one.
    static let conflictID = "inputConflict"

    // MARK: - Sizes

    static let chipSpacing: CGFloat = 8
    /// From the outer edge of the row.
    static let inset: CGFloat = 10
    private static let nameStart: CGFloat = inset + 40 + chipSpacing
    private static let chipHeight: CGFloat = 48

    /// The same for all rows of a column, so that the chips line up under their headings.
    static func chipWidth(rowWidth: CGFloat, textScale: CGFloat) -> CGFloat {
        (rowWidth >= 380 ? 84 : rowWidth >= 310 ? 66 : 60) * textScale
    }

    private var chipWidth: CGFloat { Self.chipWidth(rowWidth: width, textScale: textScale) }

    /// Beside the widest single word of a name.
    private var listeningRoom: CGFloat {
        width - Self.nameStart - 70 * textScale - Self.chipSpacing - Self.inset
    }

    private func listeningWidth(_ kind: InputMappingEditor.Kind) -> CGFloat {
        min(listeningRoom, (kind == .key ? 152 : 144) * textScale)
    }

    private var listening: InputMappingEditor.Kind? {
        if case .listening(let chip) = state, chip.drum == drum { return chip.kind }
        return nil
    }

    private var conflict: InputMappingEditor.Conflict? {
        if case .conflict(let conflict) = state, conflict.drum == drum { return conflict }
        return nil
    }

    private var kinds: [InputMappingEditor.Kind] {
        let all: [InputMappingEditor.Kind] = hasKeys ? [.key, .pad] : [.pad]
        guard let listening else { return all }
        // The wide chip covers the other one where there is no room for both.
        let fits = listeningRoom - listeningWidth(listening) >= Self.chipSpacing + chipWidth
        return fits ? all : [listening]
    }

    // MARK: - Body

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .circular)
        VStack(spacing: 0) {
            HStack(spacing: Self.chipSpacing) {
                ToyboxDrumPicture(drum: drum)
                Text(drum.displayName)
                    .font(ToyboxType.rubik(17, weight: .extraBold))
                    .foregroundStyle(theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(kinds, id: \.self) { kind in
                    if kind == listening {
                        listeningChip(Chip(drum: drum, kind: kind))
                    } else {
                        chip(Chip(drum: drum, kind: kind), mapping: kind == .key ? key : pad)
                    }
                }
            }
            .padding(.horizontal, Self.inset)
            .padding(.vertical, 7)
            if let conflict {
                strip(conflict)
            }
        }
        .frame(width: width)
        .background(theme.card)
        .clipShape(shape)
        .overlay { shape.strokeBorder(theme.outline, lineWidth: ToyboxMetrics.outlineWidth) }
    }

    // MARK: - Chips

    private func chip(_ chip: Chip, mapping: Mapping?) -> some View {
        let isAvailable = chip.kind == .key || hasSource
        return Button { actions.tap(chip) } label: {
            Group {
                switch mapping {
                case .key(let name):
                    Text(KeyName.text(for: name))
                case .pad(let note):
                    HStack(spacing: 6) {
                        ToyboxPadIcon()
                        Text(verbatim: "\(note)").monospacedDigit()
                    }
                case nil:
                    Image(systemName: "plus").foregroundStyle(theme.mutedText)
                }
            }
            .font(ToyboxType.bodyStrong)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(isAvailable ? theme.ink : theme.mutedText)
            .padding(.horizontal, 3)
            .frame(width: chipWidth)
            .frame(minHeight: Self.chipHeight)
        }
        .buttonStyle(MappingChipStyle(isAvailable: isAvailable))
        .disabled(!isAvailable)
        .accessibilityLabel(chip.label(mapping))
        .help(chip.label(mapping))
        .accessibilityHint(isAvailable ? (chip.kind == .key ? "Sets a new key" : "Sets a new pad") : "")
        .accessibilityIdentifier(chip.identifier)
    }

    private func listeningChip(_ chip: Chip) -> some View {
        let prompt = chip.kind == .key ? "Press a key…" : "Hit a pad…"
        let clear = "Clear \(chip.kind == .key ? "key" : "pad") for \(drum.displayName)"
        let shape = RoundedRectangle(cornerRadius: 14, style: .circular)
        return HStack(spacing: 0) {
            Button { actions.tap(chip) } label: {
                Text(prompt)
                    .font(ToyboxType.bodyStrong)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("\(drum.displayName), \(prompt)")
            .accessibilityHint("Stops listening")
            .accessibilityIdentifier(chip.identifier)
            Rectangle().fill(theme.outline).frame(width: 2)
            Button(action: actions.clear) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: ToyboxMetrics.minTouchTarget)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(clear)
            .accessibilityIdentifier("inputClear")
            .help(clear)
        }
        .buttonStyle(.plain)
        .foregroundStyle(theme.textOnCandy)
        .frame(width: listeningWidth(chip.kind))
        .frame(minHeight: Self.chipHeight)
        .fixedSize(horizontal: false, vertical: true)
        .background(ToyboxCandy.sun.color)
        .clipShape(shape)
        .overlay { shape.strokeBorder(theme.outline, lineWidth: 2) }
    }

    // MARK: - Conflict

    private func strip(_ conflict: InputMappingEditor.Conflict) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(theme.outline).frame(height: ToyboxMetrics.outlineWidth)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    message(conflict).frame(idealWidth: 124 * textScale, maxWidth: .infinity, alignment: .leading)
                    buttons
                }
                VStack(alignment: .trailing, spacing: 2) {
                    message(conflict).frame(maxWidth: .infinity, alignment: .leading)
                    buttons
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, Self.inset)
            .padding(.vertical, 5)
            // Closes the row in place of its bottom edge.
            .padding(.bottom, 1)
        }
        .background(theme.alert)
    }

    private func message(_ conflict: InputMappingEditor.Conflict) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 15, weight: .bold))
                .accessibilityHidden(true)
            Text(conflict.message)
                .font(ToyboxType.rubik(14, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(theme.textOnCandy)
    }

    private var buttons: some View {
        HStack(spacing: 4) {
            ToyboxOutlineButton("Replace", minHeight: ToyboxMetrics.minTouchTarget, action: actions.replace)
                .accessibilityIdentifier("inputReplace")
            ToyboxDestructiveButton("Cancel", systemImage: nil, action: actions.cancel)
                // Dark text, because the strip is pink in Dark too.
                .environment(\.colorScheme, .light)
                .accessibilityIdentifier("inputConflictCancel")
        }
        .fixedSize()
        // To the end of the strip. Not all of it: a low window shows less than the strip, and needs the buttons.
        .background { Color.clear.padding(.bottom, -6).id(Self.conflictID) }
    }
}

extension InputMappingEditor.Chip {
    var identifier: String { "input\(kind == .key ? "Key" : "Pad")-\(drum.storageKey)" }
}

private struct MappingChipStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme

    let isAvailable: Bool

    func makeBody(configuration: Configuration) -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        return configuration.label.toyboxSlab(
            fill: configuration.isPressed ? theme.neutralChip : theme.card,
            outlineColor: isAvailable ? theme.outline : theme.unavailableOutline,
            outlineWidth: 2,
            cornerRadius: 14,
            shadowOffset: ToyboxMetrics.noShadow,
            isDashed: !isAvailable
        )
    }
}

/// Above the chips of a column of rows.
struct InputColumnHeadings: View {
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    let rowWidth: CGFloat
    let hasKeys: Bool

    var body: some View {
        HStack(spacing: InputMappingRow.chipSpacing) {
            Spacer(minLength: 0)
            if hasKeys {
                heading("KEY") { Image(systemName: "keyboard").accessibilityHidden(true) }
            }
            heading("MIDI") { ToyboxMIDIIcon(size: 12) }
        }
        .padding(.trailing, InputMappingRow.inset)
        .frame(width: rowWidth)
    }

    private func heading(_ title: String, @ViewBuilder icon: () -> some View) -> some View {
        HStack(spacing: 4) {
            icon()
            Text(title).tracking(ToyboxType.statLabelTracking)
        }
        .font(ToyboxType.statLabel)
        .foregroundStyle(ToyboxTheme.resolve(colorScheme).mutedText)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(width: InputMappingRow.chipWidth(rowWidth: rowWidth, textScale: textScale))
    }
}

/// A drum pad from above, in the colour of the text beside it.
struct ToyboxPadIcon: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 4, style: .circular)
            .strokeBorder(lineWidth: 2)
            .overlay { Circle().strokeBorder(lineWidth: 2).padding(4) }
            .frame(width: 15, height: 15)
            .accessibilityHidden(true)
    }
}

/// A MIDI socket.
struct ToyboxMIDIIcon: View {
    let size: CGFloat

    var body: some View {
        Circle()
            .strokeBorder(lineWidth: size / 10)
            .overlay {
                ForEach(0..<5, id: \.self) { index in
                    let angle = Double(index) * 2 * .pi / 5 + .pi / 2
                    Circle()
                        .frame(width: size / 8, height: size / 8)
                        .offset(x: cos(angle) * size * 0.25, y: sin(angle) * size * 0.25)
                }
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

#if DEBUG
private struct InputMappingRowStates: View {
    var body: some View {
        VStack(spacing: 8) {
            ForEach([391, 318, 288] as [CGFloat], id: \.self) { width in
                let row = { (state: InputMappingEditor.State, hasSource: Bool) in
                    InputMappingRow(
                        drum: .hiHatPedal, width: width, pad: .pad(44), state: state, hasSource: hasSource
                    )
                }
                row(.idle, true)
                row(.idle, false)
                row(.listening(.init(drum: .hiHatPedal, kind: .key)), true)
                row(.conflict(.init(drum: .hiHatPedal, mapping: .pad(38), owner: .snare)), true)
            }
        }
        .padding()
        .toyboxSurface()
    }
}

#Preview("Input rows, Light") { InputMappingRowStates().preferredColorScheme(.light) }
#Preview("Input rows, Dark") { InputMappingRowStates().preferredColorScheme(.dark) }
#endif
