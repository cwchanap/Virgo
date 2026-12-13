// Virgo/components/Toybox/ToyboxToggle.swift
import SwiftUI

/// Toybox pill toggle treatment from the gameplay mockup: a 52pt outlined pill
/// that takes the ink fill + selected text when on, plain card fill + ink text
/// when off. State reads from the fill; there is no thumb knob.
struct ToyboxPillToggleStyle: ToggleStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    /// The mockup pads 14/18 around a leading icon and 18/18 without one.
    var hasLeadingIcon: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        // The pill's visual face is a Button (pointer click + keyboard flip,
        // inert when the environment disables it), but the accessibility face
        // is replaced with a native Toggle so VoiceOver sees a real
        // checkbox/switch role with a 0/1 value — never a plain button.
        return Button(action: { configuration.isOn.toggle() }, label: {
            configuration.label
                .font(ToyboxType.rubik(15, weight: .extraBold))
                .foregroundStyle(configuration.isOn ? theme.selectedText : theme.ink)
                .padding(.leading, hasLeadingIcon ? 14 : 18)
                .padding(.trailing, 18)
                .frame(minWidth: ToyboxMetrics.minTouchTarget, minHeight: ToyboxMetrics.togglePillHeight)
                .toyboxSlab(
                    fill: configuration.isOn ? theme.selectedFill : theme.card,
                    outlineColor: theme.outline,
                    outlineWidth: ToyboxMetrics.outlineWidth,
                    cornerRadius: ToyboxMetrics.togglePillRadius,
                    shadowOffset: ToyboxMetrics.noShadow
                )
        })
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) {
                configuration.label
            }
        }
        .opacity(isEnabled ? 1 : 0.45)
    }
}

/// Convenience toggle over the native `Toggle` + `ToyboxPillToggleStyle`, so
/// the control keeps real native toggle accessibility semantics. Supports one
/// static label or distinct on/off labels matching the mockup
/// ("Click on" / "Click off").
struct ToyboxToggle: View {
    private let onLabel: String
    private let offLabel: String
    private let systemImage: String?
    @Binding private var isOn: Bool

    init(_ label: String, systemImage: String? = nil, isOn: Binding<Bool>) {
        self.init(onLabel: label, offLabel: label, systemImage: systemImage, isOn: isOn)
    }

    init(onLabel: String, offLabel: String, systemImage: String? = nil, isOn: Binding<Bool>) {
        self.onLabel = onLabel
        self.offLabel = offLabel
        self.systemImage = systemImage
        self._isOn = isOn
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(isOn ? onLabel : offLabel)
            }
        }
        .toggleStyle(ToyboxPillToggleStyle(hasLeadingIcon: systemImage != nil))
    }
}
