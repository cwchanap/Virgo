import Foundation
import SwiftData
import Testing
@testable import Virgo

@Suite("Chart Practice State Loader Tests")
@MainActor
struct ChartPracticeStateLoaderTests {
    @Test("loader starts unresolved and disables practice")
    func initialStateIsLoading() {
        let loader = ChartPracticeStateLoader()

        #expect(loader.state == .loading)
        #expect(loader.state.isResolved == false)
        #expect(loader.state.isPracticeEnabled == false)
    }

    @Test("invalid persisted metadata surfaces a fatal initial state")
    func invalidMetadataInitialStateIsFatal() {
        // `.invalid` means the persisted blob no longer decodes, so
        // `ChartPracticeState.initial` — the synchronous seed the loader
        // and cards read before any async resolution — must be fatal.
        let chart = Chart(difficulty: .hard)
        chart.rhythmMetadataData = Data("corrupt".utf8)

        let state = ChartPracticeState.initial(chart: chart)

        #expect(state.isResolved)
        #expect(!state.isPracticeEnabled)
        #expect(state.chipText?.hasPrefix("Can't play: ") == true)
        #expect(
            state.reason
                == "Unsupported chart timing: The saved chart timing is inconsistent."
        )
    }

    @Test("loading the same chart resolves only once")
    func repeatedLoadUsesCachedState() async throws {
        let context = TestContainer.isolatedContainer().context
        let chart = Chart(difficulty: .easy)
        context.insert(chart)
        try context.save()
        var resolutionCount = 0
        let loader = ChartPracticeStateLoader { chart in
            resolutionCount += 1
            return ChartPracticeState.resolve(chart: chart)
        }

        await loader.load(chart: chart)
        await loader.load(chart: chart)

        #expect(resolutionCount == 1)
        #expect(loader.state.isResolved)
        #expect(loader.state.isPracticeEnabled)
    }

    @Test("loading a different chart invalidates the cached identity")
    func differentChartResolvesAgain() async throws {
        let context = TestContainer.isolatedContainer().context
        let first = Chart(difficulty: .easy)
        let second = Chart(difficulty: .hard)
        context.insert(first)
        context.insert(second)
        try context.save()
        var resolutionCount = 0
        let loader = ChartPracticeStateLoader { chart in
            resolutionCount += 1
            return ChartPracticeState.resolve(chart: chart)
        }

        await loader.load(chart: first)
        await loader.load(chart: second)

        #expect(resolutionCount == 2)
        #expect(loader.state.isResolved)
    }

    @Test("in-place timing mutation re-resolves even when the persistent ID is unchanged")
    func timingFingerprintChangeReResolves() async throws {
        let context = TestContainer.isolatedContainer().context
        let chart = Chart(difficulty: .easy)
        context.insert(chart)
        try context.save()
        var resolutionCount = 0
        let loader = ChartPracticeStateLoader { chart in
            resolutionCount += 1
            return ChartPracticeState.resolve(chart: chart)
        }

        await loader.load(chart: chart)
        #expect(resolutionCount == 1)

        // Simulate an in-place timing mutation: change a timing-affecting field
        // without changing the chart's persistent identity.
        chart.timeSignature = .threeFour

        await loader.load(chart: chart)
        #expect(resolutionCount == 2, "Fingerprint change must trigger re-resolution")
    }

    @Test("notes mutation re-resolves via timingRevision bump")
    func notesMutationReResolves() async throws {
        let context = TestContainer.isolatedContainer().context
        let chart = Chart(difficulty: .easy)
        context.insert(chart)
        try context.save()
        var resolutionCount = 0
        let loader = ChartPracticeStateLoader { chart in
            resolutionCount += 1
            return ChartPracticeState.resolve(chart: chart)
        }

        await loader.load(chart: chart)
        #expect(resolutionCount == 1)

        // Simulate an in-place note mutation: append a note and bump the revision.
        chart.notes.append(Note(
            interval: .quarter,
            noteType: .bass,
            measureNumber: 1,
            measureOffset: 0.0
        ))
        chart.bumpTimingRevision()

        await loader.load(chart: chart)
        #expect(resolutionCount == 2, "Notes mutation must trigger re-resolution")
    }

    @Test("timingFingerprint is relationship-free and does not fault the Song")
    func timingFingerprintIsRelationshipFree() async throws {
        // A chart with no song must produce a valid fingerprint without crashing.
        // The fingerprint must depend only on the chart-owned timingRevision
        // scalar, never on the Song relationship (which can fault during view
        // rendering). See P1: the old fingerprint read chart.timeSignature,
        // which falls back to song?.timeSignature.
        let context = TestContainer.isolatedContainer().context
        let chart = Chart(difficulty: .easy)
        context.insert(chart)
        try context.save()

        let initialFingerprint = chart.timingFingerprint
        #expect(initialFingerprint.timingRevision == 0)

        chart.bumpTimingRevision()
        let bumpedFingerprint = chart.timingFingerprint
        #expect(bumpedFingerprint.timingRevision == 1)
        #expect(initialFingerprint != bumpedFingerprint)

        // Strengthen relationship-independence: create a Song whose
        // timeSignature the chart falls back to (chart has no own
        // _timeSignature), persist both, then mutate the Song's timeSignature.
        // If the fingerprint traversed the Song relationship (as the old
        // chart.timeSignature-based fingerprint did), it would change. Since
        // it reads only the chart-owned timingRevision scalar, it must not.
        let song = Song(
            title: "Fingerprint Probe",
            artist: "Test",
            bpm: 120.0,
            duration: "1:00",
            genre: "Test",
            timeSignature: .fourFour
        )
        let relationshipChart = Chart(difficulty: .easy, song: song)
        song.charts = [relationshipChart]
        context.insert(song)
        context.insert(relationshipChart)
        try context.save()

        // Sanity: the chart falls back to the song's timeSignature because
        // the chart's own _timeSignature is nil.
        #expect(relationshipChart.timeSignature == .fourFour)

        let beforeSongMutation = relationshipChart.timingFingerprint

        // Mutate the Song's timeSignature. This changes
        // relationshipChart.timeSignature (the fallback) but must NOT change
        // the fingerprint, which reads only timingRevision.
        song.timeSignature = .threeFour
        try context.save()

        #expect(relationshipChart.timeSignature == .threeFour,
                "chart.timeSignature must reflect the mutated song timeSignature")
        let afterSongMutation = relationshipChart.timingFingerprint
        #expect(afterSongMutation == beforeSongMutation,
                "Fingerprint must not change when only the Song relationship changes")
    }

    @Test("a chart deleted before load is never resolved")
    func loadSkipsChartDeletedBeforeLoad() async throws {
        let context = TestContainer.isolatedContainer().context
        let chart = Chart(difficulty: .easy)
        context.insert(chart)
        try context.save()
        var resolutionCount = 0
        let loader = ChartPracticeStateLoader { _ in
            resolutionCount += 1
            return .loading
        }

        context.delete(chart)
        await loader.load(chart: chart)

        #expect(resolutionCount == 0)
    }

    // FIX ROUND 1 REPRODUCTION, made permanent: production delete does NOT
    // call delete on the main-context chart a row holds — it deletes the Song
    // on a background ModelContext(container) and saves. After that save the
    // retained Chart still reports isDeleted == false (pinned below), so the
    // loader must consult the store to see the deletion.
    @Test("a chart deleted by a background context before load is never resolved")
    func loadSkipsChartBackgroundDeletedBeforeLoad() async throws {
        let testContainer = TestContainer.isolatedContainer()
        let context = testContainer.context
        let song = Song(
            title: "Background Delete Evidence",
            artist: "Test",
            bpm: 120.0,
            duration: "1:00",
            genre: "Test",
            timeSignature: .fourFour
        )
        let chart = Chart(difficulty: .easy, song: song)
        song.charts = [chart]
        context.insert(song)
        try context.save()
        let chartID = chart.persistentModelID
        let songID = song.persistentModelID
        // Capture before the detached task: `container` access is main-actor bound.
        let container = testContainer.container
        var resolutionCount = 0
        let loader = ChartPracticeStateLoader { _ in
            resolutionCount += 1
            return .loading
        }

        // Production path: ServerSongStatusManager.deleteLocalSong's detached task.
        let deleted = await Task.detached {
            deleteSongInBackgroundContext(songID: songID, container: container)
        }.value
        #expect(deleted)

        // Let the main context see the change the way the app's run loop would.
        await Task.yield()
        context.processPendingChanges()

        // Pin the evidence behind the chosen existence check: the retained
        // instance does not report the deletion, its store row is gone.
        #expect(chart.isDeleted == false)
        #expect(chart.modelContext != nil)
        #expect(
            (try context.fetchCount(
                FetchDescriptor<Chart>(
                    predicate: #Predicate<Chart> { $0.persistentModelID == chartID }
                )
            )) == 0
        )

        await loader.load(chart: chart)
        #expect(resolutionCount == 0)
        #expect(loader.state.isResolved == false)
    }

    @Test("a chart deleted while load is waiting is never resolved")
    func loadSkipsChartDeletedDuringWait() async throws {
        let context = TestContainer.isolatedContainer().context
        let chart = Chart(difficulty: .easy)
        context.insert(chart)
        try context.save()
        let resolvedInitial = ChartPracticeState.resolve(chart: chart)
        try #require(resolvedInitial.isResolved)
        var resolutionCount = 0
        let gate = WaitGate()
        // Every path out of this test opens the gate: a parked waiter must
        // never outlive it (checked-continuation misuse).
        defer { gate.open() }
        let loader = ChartPracticeStateLoader(
            initialState: resolvedInitial,
            resolver: { _ in
                resolutionCount += 1
                return .loading
            },
            wait: { await gate.wait() }
        )

        let loadTask = Task { await loader.load(chart: chart) }
        // load sets `.loading` immediately before its only suspension point;
        // the resolved→loading transition proves the first existence check
        // passed and the wait has begun: the loader is parked in the gate
        // and cannot reach its second check until `open()` below, so no
        // scheduling order can move the deletion out of the between-checks
        // window. If the first check had rejected the chart, the state would
        // stay resolved and this bounded loop would exhaust, failing the
        // require below.
        var spins = 0
        while loader.state.isResolved && spins < 1_000 {
            spins += 1
            await Task.yield()
        }
        try #require(loader.state.isResolved == false, "load never began its wait")

        context.delete(chart)
        gate.open()
        await loadTask.value

        #expect(resolutionCount == 0)
        #expect(loader.state.isResolved == false)
    }

    @Test("a chart deleted by a background context while load is waiting is never resolved")
    func loadSkipsChartBackgroundDeletedDuringWait() async throws {
        let testContainer = TestContainer.isolatedContainer()
        let context = testContainer.context
        let song = Song(
            title: "Background Delete During Wait",
            artist: "Test",
            bpm: 120.0,
            duration: "1:00",
            genre: "Test",
            timeSignature: .fourFour
        )
        let chart = Chart(difficulty: .easy, song: song)
        song.charts = [chart]
        context.insert(song)
        try context.save()
        let songID = song.persistentModelID
        let container = testContainer.container
        let resolvedInitial = ChartPracticeState.resolve(chart: chart)
        try #require(resolvedInitial.isResolved)
        var resolutionCount = 0
        let gate = WaitGate()
        // Every path out of this test opens the gate: a parked waiter must
        // never outlive it (checked-continuation misuse).
        defer { gate.open() }
        let loader = ChartPracticeStateLoader(
            initialState: resolvedInitial,
            resolver: { _ in
                resolutionCount += 1
                return .loading
            },
            wait: { await gate.wait() }
        )

        let loadTask = Task { await loader.load(chart: chart) }
        // Same proof as the same-context case: reaching `.loading` means the
        // first existence check passed, and the loader stays parked in the
        // gate until `open()` — the background delete below always lands
        // strictly between load's two checks, whatever the scheduling order.
        var spins = 0
        while loader.state.isResolved && spins < 1_000 {
            spins += 1
            await Task.yield()
        }
        try #require(loader.state.isResolved == false, "load never began its wait")

        #expect(deleteSongInBackgroundContext(songID: songID, container: container))
        gate.open()
        await loadTask.value

        #expect(resolutionCount == 0)
        #expect(loader.state.isResolved == false)
    }

    @Test("a never-inserted chart still resolves")
    func loadResolvesNeverInsertedChart() async {
        // Mock/preview charts have a temporary persistent ID and no context;
        // the loader must treat them as usable so gameplay preparation for
        // mock charts keeps working.
        let chart = Chart(difficulty: .easy)
        var resolutionCount = 0
        let loader = ChartPracticeStateLoader { _ in
            resolutionCount += 1
            return .loading
        }

        await loader.load(chart: chart)

        #expect(resolutionCount == 1)
    }

    // FIX ROUND 1: a detached persisted chart (inserted, saved, then its
    // container — with it the context — discarded) has a permanent ID and a
    // nil context, which is exactly what `isModelAvailable` tells apart from
    // a never-inserted mock chart — so the loader must skip it too.
    @Test("a detached persisted chart is never resolved")
    func loadSkipsDetachedPersistedChart() async throws {
        let detachedChart = try await DetachedPersistedChartFixture.make()

        // Precondition: detached and persisted — permanent ID, no context,
        // not flagged deleted.
        #expect(detachedChart.modelContext == nil)
        #expect(detachedChart.isDeleted == false)

        var resolutionCount = 0
        let loader = ChartPracticeStateLoader { _ in
            resolutionCount += 1
            return .loading
        }

        await loader.load(chart: detachedChart)

        #expect(resolutionCount == 0)
        #expect(loader.state.isResolved == false)
    }
}

/// Test-owned gate standing in for the loader's injected wait: `wait()`
/// parks on a continuation until the test calls `open()` once, so the test
/// controls exactly when the loader resumes past its between-checks wait.
/// If `open()` runs before the loader enters `wait()` (the spin can observe
/// `.loading` first), the flag releases the parked call immediately.
@MainActor
private final class WaitGate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var opened = false

    func wait() async {
        if opened { return }
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }

    func open() {
        opened = true
        continuation?.resume()
        continuation = nil
    }
}

/// Mirrors production `ServerSongStatusManager.deleteLocalSong`: a separate
/// `ModelContext(container)` fetches the Song by `PersistentIdentifier` and
/// deletes it (charts cascade). Nonisolated so it can run inline on the main
/// actor or inside a `Task.detached` like production does.
private func deleteSongInBackgroundContext(
    songID: PersistentIdentifier,
    container: ModelContainer
) -> Bool {
    let backgroundContext = ModelContext(container)
    do {
        let descriptor = FetchDescriptor<Song>(
            predicate: #Predicate<Song> { $0.persistentModelID == songID }
        )
        guard let songToDelete = try backgroundContext.fetch(descriptor).first else {
            return false
        }
        backgroundContext.delete(songToDelete)
        try backgroundContext.save()
        return true
    } catch {
        backgroundContext.rollback()
        return false
    }
}
