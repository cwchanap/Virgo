// Virgo/components/Toybox/ToyboxScreenHeader.swift
import SwiftUI

/// Toybox screen header: the VIRGO wordmark sticker beside the screen title,
/// with an optional subtitle. NO dock, NO search field, NO feature actions.
/// `isNarrow` switches to the compact sticker + stacked subtitle layout.
struct ToyboxScreenHeader: View {
    @Environment(\.colorScheme) private var colorScheme

    private let title: String
    private let subtitle: String?
    private let isNarrow: Bool

    init(title: String, subtitle: String? = nil, isNarrow: Bool = false) {
        self.title = title
        self.subtitle = subtitle
        self.isNarrow = isNarrow
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        // Spacings combine the mockup flex gap with the title's margin-left:
        // full 16px + 12px = 28pt; narrow 12px + 8px = 20pt.
        if isNarrow {
            HStack(alignment: .center, spacing: 20) {
                ToyboxSticker.virgo(compact: true)
                VStack(alignment: .leading, spacing: 2) {
                    headerText(title)
                        .font(ToyboxType.rubik(32, weight: .black))
                        .tracking(-0.64)
                        .foregroundStyle(theme.ink)
                    if let subtitle {
                        headerText(subtitle)
                            .font(ToyboxType.rubik(16, weight: .medium))
                            .foregroundStyle(theme.mutedText)
                    }
                }
            }
        } else {
            HStack(alignment: .center, spacing: 28) {
                ToyboxSticker.virgo(compact: false)
                headerText(title)
                    .font(ToyboxType.display)
                    .tracking(ToyboxType.displayTracking)
                    .foregroundStyle(theme.ink)
                Spacer(minLength: 0)
                if let subtitle {
                    headerText(subtitle)
                        .font(ToyboxType.rubik(16, weight: .medium))
                        .foregroundStyle(theme.mutedText)
                }
            }
        }
    }

    /// Explicit element + label so VoiceOver (and hosted AX probes) read the
    /// text directly instead of relying on ambient Text node materialization.
    private func headerText(_ text: String) -> some View {
        Text(text)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
    }
}
