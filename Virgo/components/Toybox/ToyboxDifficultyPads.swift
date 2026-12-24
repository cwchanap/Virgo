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

/// The present difficulty pads (`E M H EX` in `sortOrder`): flat candy pads
/// filled with each level's colour. Missing charts render no pad. Value-only
/// input — `[Difficulty: Int?]` where key presence means the chart exists and
/// the payload is the optional numeric level. No SwiftData reads and no
/// parallel difficulty enum — the production `Difficulty` is reused directly.
struct ToyboxDifficultyPads: View {
    @Environment(\.colorScheme) private var colorScheme

    private static let padSpacing: CGFloat = 6

    private let available: [Difficulty: Int?]
    private let onSelect: ((Difficulty) -> Void)?
    private let compact: Bool

    /// Full initializer: level-bearing availability. `onSelect != nil` turns
    /// every present pad into a native `Button`; `nil` renders the
    /// noninteractive summary mode.
    init(
        available: [Difficulty: Int?],
        onSelect: ((Difficulty) -> Void)? = nil,
        compact: Bool = false
    ) {
        self.available = available
        self.onSelect = onSelect
        self.compact = compact
    }

    /// Summary-card convenience: availability only, no levels, noninteractive.
    /// `compact` is the 30pt size of the narrow song row.
    init(available: Set<Difficulty>, compact: Bool = false) {
        self.init(
            available: Dictionary(uniqueKeysWithValues: available.map { ($0, nil) }),
            compact: compact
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

    private var padSize: CGFloat {
        compact ? ToyboxMetrics.difficultyPadCompactSize : ToyboxMetrics.difficultyPadSize
    }

    /// Present charts only, in `sortOrder`.
    private var presentDifficulties: [Difficulty] {
        Self.canonicalOrder.filter { available[$0] != nil }
    }

    var body: some View {
        let theme = ToyboxTheme.resolve(colorScheme)
        let pads = HStack(spacing: Self.padSpacing) {
            ForEach(presentDifficulties, id: \.self) { difficulty in
                // Present by construction; unwrap the outer presence optional.
                presentPad(difficulty, level: available[difficulty] ?? nil, theme: theme)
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
                    .font(ToyboxType.rubik(compact ? 12 : 14, weight: .extraBold))
            }
        }
        .foregroundStyle(theme.textOnCandy)
        .frame(minWidth: padSize, minHeight: padSize)
        .background(
            RoundedRectangle(cornerRadius: ToyboxMetrics.chipRadius)
                .fill(difficulty.toyboxCandy.color)
        )
    }
}
