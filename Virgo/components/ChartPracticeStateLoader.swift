import SwiftData
import SwiftUI

@MainActor
final class ChartPracticeStateLoader: ObservableObject {
    typealias Resolver = @MainActor (Chart) -> ChartPracticeState

    @Published private(set) var state: ChartPracticeState

    private var loadedChartID: PersistentIdentifier?
    private var loadedFingerprint: ChartTimingFingerprint?
    private let resolver: Resolver
    private let wait: () async -> Void

    init(
        initialState: ChartPracticeState? = nil,
        resolver: Resolver? = nil,
        wait: (() async -> Void)? = nil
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
        // `wait` is load's single suspension point between its two existence
        // checks; the default yields once. Tests inject a gate here to land
        // their deletion strictly between the checks.
        self.wait = wait ?? { await Task.yield() }
    }

    func load(chart: Chart) async {
        // Entry guard: a cancelled-before-start .task still executes
        // this closure, and the touches below (persistentModelID,
        // timingFingerprint, rhythmMetadataState) trap fatally on a
        // chart whose context was torn down first (CI host crash in
        // a removed picker-card test: mock chart, temporary ID,
        // discarded with its per-test container before this task ran).
        guard !Task.isCancelled else { return }

        let known = await SongStoreLock.read { () -> (ChartTimingFingerprint, ChartPracticeState)? in
            guard Self.chartIsUsable(chart) else { return nil }
            return (chart.timingFingerprint, .initial(chart: chart))
        }
        guard let known, let (fingerprint, initialState) = known else { return }
        // The ID is also readable once the chart is deleted.
        let chartID = chart.persistentModelID
        guard loadedChartID != chartID || loadedFingerprint != fingerprint else { return }

        if initialState.isResolved {
            state = initialState
            loadedChartID = chartID
            loadedFingerprint = fingerprint
            return
        }

        state = .loading
        await wait()

        // Resolving walks the chart's notes, so a delete must not commit on the way.
        let resolved = await SongStoreLock.read { () -> ChartPracticeState? in
            Self.chartIsUsable(chart) ? resolver(chart) : nil
        }
        guard let resolved, let resolvedState = resolved, !Task.isCancelled else { return }

        state = resolvedState
        loadedChartID = chartID
        loadedFingerprint = fingerprint
    }

    /// Delete can remove a chart while a row's timing check is still waiting;
    /// reading a deleted SwiftData model traps. The shared availability guard
    /// rejects a detached (context-torn-down) persisted chart while
    /// never-inserted mock/preview charts stay usable, and the shared store
    /// probe sees a background delete — the retained instance keeps reporting
    /// `isDeleted == false` — plus a same-context `isDeleted` and a throwing
    /// probe (fails closed). See `SongRelationshipLoader.hasStoreRow`.
    private static func chartIsUsable(_ chart: Chart) -> Bool {
        SongRelationshipLoader.isModelAvailable(chart) && SongRelationshipLoader.hasStoreRow(chart)
    }
}
