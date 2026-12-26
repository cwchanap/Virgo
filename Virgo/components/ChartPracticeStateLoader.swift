import SwiftData
import SwiftUI

@MainActor
final class ChartPracticeStateLoader: ObservableObject {
    typealias Resolver = @MainActor (Chart) -> ChartPracticeState

    @Published private(set) var state: ChartPracticeState

    private var loadedChartID: PersistentIdentifier?
    private var loadedFingerprint: ChartTimingFingerprint?
    private let resolver: Resolver

    init(
        initialState: ChartPracticeState? = nil,
        resolver: Resolver? = nil
    ) {
        // Resolve defaults inside the initializer body rather than as default
        // argument expressions. Under Swift 6, default arguments are evaluated
        // in the caller's isolation context, so defaults that reference
        // `@MainActor`-isolated symbols (`.loading`, `ChartPracticeState.resolve`)
        // would warn or error. Materializing them here keeps the access on the
        // `@MainActor` initializer context. `resolver` is an optional closure,
        // which is implicitly escaping, so no `@escaping` annotation is needed.
        self.state = initialState ?? .loading
        self.resolver = resolver ?? { ChartPracticeState.resolve(chart: $0) }
    }

    func load(chart: Chart) async {
        // Entry guard: a cancelled-before-start .task still executes
        // this closure, and the touches below (persistentModelID,
        // timingFingerprint, rhythmMetadataState) trap fatally on a
        // chart whose context was torn down first (CI host crash in
        // testChartSelectionCard: mock chart, temporary ID, discarded
        // with its per-test container before this task ran).
        guard !Task.isCancelled, Self.chartIsUsable(chart) else { return }

        let chartID = chart.persistentModelID
        let fingerprint = chart.timingFingerprint
        guard loadedChartID != chartID || loadedFingerprint != fingerprint else { return }

        let initialState = ChartPracticeState.initial(chart: chart)
        if initialState.isResolved {
            state = initialState
            loadedChartID = chartID
            loadedFingerprint = fingerprint
            return
        }

        state = .loading
        await Task.yield()
        guard !Task.isCancelled, Self.chartIsUsable(chart) else { return }

        let resolvedState = resolver(chart)
        guard !Task.isCancelled else { return }

        state = resolvedState
        loadedChartID = chartID
        loadedFingerprint = fingerprint
    }

    /// Delete can remove a chart while a row's timing check is still waiting;
    /// reading a deleted SwiftData model traps. Same-context deletion reports
    /// `isDeleted` immediately, but production deletes on a background
    /// `ModelContext(container)` and saves — the retained instance then keeps
    /// reporting `isDeleted == false`, so the store itself is asked instead.
    /// A context fetch includes pending changes, so never-inserted charts
    /// (mock/preview, no context) and not-yet-saved charts stay usable — only
    /// deletion skips the load.
    private static func chartIsUsable(_ chart: Chart) -> Bool {
        guard !chart.isDeleted else { return false }
        guard let context = chart.modelContext else { return true }
        let chartID = chart.persistentModelID
        let remaining = (try? context.fetchCount(FetchDescriptor<Chart>(
            predicate: #Predicate<Chart> { $0.persistentModelID == chartID }
        ))) ?? 0
        return remaining > 0
    }
}
