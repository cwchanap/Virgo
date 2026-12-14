import SwiftUI

extension Difficulty {
    /// Mockup pad code (`toybox-03-songs.html`): E / M / H / EX.
    var toyboxCode: String {
        switch self {
        case .easy: return "E"
        case .medium: return "M"
        case .hard: return "H"
        case .expert: return "EX"
        }
    }
}

/// The four fixed difficulty pads (`E M H EX` in `sortOrder`): candy pads for
/// charts that exist, dashed unavailable pads for missing ones. Value-only
/// input — `[Difficulty: Int?]` where key presence means the chart exists and
/// the payload is the optional numeric level. No SwiftData reads and no
/// parallel difficulty enum — the production `Difficulty` is reused directly.
struct ToyboxDifficultyPads: View {
    @Environment(\.colorScheme) private var colorScheme

    private static let padSpacing: CGFloat = 6

    private let available: [Difficulty: Int?]
    private let tint: ToyboxCandy
    private let onSelect: ((Difficulty) -> Void)?

    /// Full initializer: level-bearing availability. `onSelect != nil` turns
    /// every present pad into a native `Button` (missing pads stay disabled);
    /// `nil` renders the noninteractive summary mode.
    init(
        available: [Difficulty: Int?],
        tint: ToyboxCandy,
        onSelect: ((Difficulty) -> Void)? = nil
    ) {
        self.available = available
        self.tint = tint
        self.onSelect = onSelect
    }

    /// Summary-card convenience: availability only, no levels, noninteractive.
    init(available: Set<Difficulty>, tint: ToyboxCandy) {
        self.init(
            available: Dictionary(uniqueKeysWithValues: available.map { ($0, nil) }),
            tint: tint
        )
    }

    /// Pure label for the summary pads' single semantic container:
    /// `"Charts: Hard, Expert"` / `"Charts: Hard 70, Expert 90"` / `"Charts: None"`.
    static func summaryAccessibilityLabel(for available: [Difficulty: Int?]) -> String {
        let names = canonicalOrder.compactMap { difficulty -> String? in
            guard let level = available[difficulty] else { return nil }
            return level.map { "\(difficulty.rawValue) \($0)" } ?? difficulty.rawValue
        }
        return names.isEmpty ? "Charts: None" : "Charts: " + names.joined(separator: ", ")
    }

    private static var canonicalOrder: [Difficulty] {
        Difficulty.allCases.sorted { $0.sortOrder < $1.sortOrder }
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let pads = HStack(spacing: Self.padSpacing) {
            ForEach(Self.canonicalOrder, id: \.self) { difficulty in
                pad(for: difficulty, theme: theme)
            }
        }
        if onSelect == nil {
            // Summary mode: one semantic element; per-pad labels are ignored.
            pads
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Self.summaryAccessibilityLabel(for: available))
        } else {
            pads
        }
    }

    @ViewBuilder
    private func pad(for difficulty: Difficulty, theme: ToyboxTheme) -> some View {
        if let level = available[difficulty] {
            presentPad(difficulty, level: level, theme: theme)
        } else {
            missingPad(difficulty, theme: theme)
                // Interactive mode gives EVERY position the same 44×44 slot
                // footprint (the 38pt dashed artwork stays centered inside);
                // summary mode keeps the bare 38pt pads.
                .frame(
                    minWidth: onSelect != nil ? ToyboxMetrics.minTouchTarget : nil,
                    minHeight: onSelect != nil ? ToyboxMetrics.minTouchTarget : nil
                )
        }
    }

    @ViewBuilder
    private func presentPad(_ difficulty: Difficulty, level: Int?, theme: ToyboxTheme) -> some View {
        if let onSelect {
            Button {
                onSelect(difficulty)
            } label: {
                // 44×44 native interactive target INSIDE the label — the frame
                // and content shape must belong to the button's label so the
                // whole square is the tappable hit region (the 38pt visual pad
                // sits centered).
                presentPadLabel(difficulty, level: level, theme: theme)
                    .frame(minWidth: ToyboxMetrics.minTouchTarget, minHeight: ToyboxMetrics.minTouchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                level.map { "\(difficulty.rawValue), level \($0)" } ?? difficulty.rawValue
            )
        } else {
            presentPadLabel(difficulty, level: level, theme: theme)
        }
    }

    private func presentPadLabel(
        _ difficulty: Difficulty,
        level: Int?,
        theme: ToyboxTheme
    ) -> some View {
        Group {
            if let level {
                VStack(spacing: 1) {
                    Text(difficulty.toyboxCode)
                        .font(ToyboxType.rubik(14, weight: .extraBold))
                    Text("\(level)")
                        .font(ToyboxType.rubik(10, weight: .extraBold))
                        .monospacedDigit()
                }
            } else {
                Text(difficulty.toyboxCode)
                    .font(ToyboxType.rubik(14, weight: .extraBold))
            }
        }
        .foregroundStyle(theme.textOnCandy)
        .frame(minWidth: ToyboxMetrics.difficultyPadSize, minHeight: ToyboxMetrics.difficultyPadSize)
        .background(
            RoundedRectangle(cornerRadius: ToyboxMetrics.chipRadius)
                .fill(tint.color)
        )
    }

    /// Missing chart: transparent pad with the dashed unavailable outline.
    /// Always disabled — never a button, in either mode.
    private func missingPad(_ difficulty: Difficulty, theme: ToyboxTheme) -> some View {
        Text(difficulty.toyboxCode)
            .font(ToyboxType.rubik(14, weight: .extraBold))
            .foregroundStyle(theme.mutedText)
            .frame(minWidth: ToyboxMetrics.difficultyPadSize, minHeight: ToyboxMetrics.difficultyPadSize)
            .toyboxSlab(
                fill: Color.clear,
                outlineColor: theme.unavailableOutline,
                outlineWidth: ToyboxMetrics.dashedOutlineWidth,
                cornerRadius: ToyboxMetrics.chipRadius,
                shadowOffset: ToyboxMetrics.noShadow,
                isDashed: true
            )
            .disabled(true)
            // The labeled element wraps the disabled view — a disabled element
            // would be pruned to an unlabeled node in the hosted a11y tree.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(difficulty.rawValue), unavailable")
    }
}
