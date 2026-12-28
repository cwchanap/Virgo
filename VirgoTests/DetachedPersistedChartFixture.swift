//
//  DetachedPersistedChartFixture.swift
//  VirgoTests
//
//  FIX ROUND 2 (VIRGO-39): the detached persisted chart fixture moved out of
//  SongScoresViewAfterDeleteTests' macOS-only block — the unit-test target
//  also builds for iPad, where ChartPracticeStateLoaderTests needs it too.
//  Pure SwiftData, no hosted-window parts.
//

import Foundation
import SwiftData
@testable import Virgo

/// A chart that was inserted and saved, then had its container — with it
/// the context — discarded: permanent ID, `modelContext == nil`.
enum DetachedPersistedChartFixture {
    @MainActor
    static func make() async throws -> Chart {
        let chart: Chart = try {
            let schema = Schema([
                Song.self, Chart.self, Note.self, ChartControlEvent.self,
                ServerSong.self, ServerChart.self, ScoreRecord.self
            ])
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]
            )
            let context = container.mainContext
            let chart = Chart(difficulty: .easy)
            context.insert(chart)
            try context.save()
            return chart
        }()
        // The container's teardown — what nils the chart's context — rides
        // runloop-pool drains whose timing varies with preceding work, so
        // poll (bounded) until the chart is actually detached.
        var spins = 0
        while chart.modelContext != nil, spins < 50 {
            spins += 1
            await Task.yield()
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        return chart
    }
}
