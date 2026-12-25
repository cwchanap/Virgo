import Testing
@testable import Virgo

@Suite("Server catalog display state")
struct ServerCatalogDisplayStateTests {
    struct Situation: CustomTestStringConvertible, Sendable {
        let testDescription: String
        var hasCached = false
        var hasMatches = false
        var isAutomaticRefreshPending = false
        var isRefreshing = false
        var refreshFailed = false
        let expected: ServerCatalogDisplayState
    }

    @Test("Every situation in the spec's table has its state", arguments: [
        Situation(testDescription: "first refresh pending", isAutomaticRefreshPending: true, expected: .loading),
        Situation(testDescription: "first refresh running", isRefreshing: true, expected: .loading),
        Situation(testDescription: "nothing cached, failed", refreshFailed: true, expected: .unavailable),
        Situation(testDescription: "nothing cached, succeeded", expected: .empty),
        Situation(testDescription: "no match", hasCached: true, expected: .noMatches(refreshFailed: false)),
        Situation(
            testDescription: "no match after a failure",
            hasCached: true, refreshFailed: true, expected: .noMatches(refreshFailed: true)
        ),
        Situation(
            testDescription: "cached songs after a failure",
            hasCached: true, hasMatches: true, refreshFailed: true, expected: .songs(refreshFailed: true)
        ),
        Situation(
            testDescription: "cached songs while refreshing",
            hasCached: true, hasMatches: true, isRefreshing: true, expected: .songs(refreshFailed: false)
        ),
        Situation(
            testDescription: "cached songs before the list has opened",
            hasCached: true, hasMatches: true, isAutomaticRefreshPending: true,
            expected: .songs(refreshFailed: false)
        )
    ])
    func state(_ situation: Situation) {
        let state = ServerCatalogDisplayState.resolve(
            hasCached: situation.hasCached,
            hasMatches: situation.hasMatches,
            isAutomaticRefreshPending: situation.isAutomaticRefreshPending,
            isRefreshing: situation.isRefreshing,
            refreshFailed: situation.refreshFailed
        )

        #expect(state == situation.expected)
    }
}
