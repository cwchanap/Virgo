//
//  UITestScoreSeedTests.swift
//  VirgoTests
//
//  The `-UITesting` score seed for Thunder Beat (VIRGO-39): the song sheet's
//  trophy controls and the Scores screen render from these two recorded attempts.
//

import Testing
import SwiftData
import Foundation
@testable import Virgo

@Suite("UITest Score Seed Tests")
@MainActor
struct UITestScoreSeedTests {

    @Test("Seeding Thunder Beat records a full-speed Easy best and a 75% Medium attempt")
    func testSeedsBestAndSlowedAttempts() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let template = try #require(Song.sampleData.first { $0.title == "Thunder Beat" })
            let song = Song.insertFixtureCopy(
                from: template,
                into: context,
                genre: "DTX Import",
                isServerImported: true
            )
            try context.save()

            ContentView.seedThunderBeatScoreAttempts(in: context, for: song)

            let service = ScorePersistenceService(modelContext: context)
            let easy = try #require(song.charts.first { $0.difficulty == .easy })
            let medium = try #require(song.charts.first { $0.difficulty == .medium })
            let templateEasy = try #require(template.charts.first { $0.difficulty == .easy })
            let templateMedium = try #require(template.charts.first { $0.difficulty == .medium })

            for (chart, templateChart) in [(easy, templateEasy), (medium, templateMedium)] {
                #expect(chart.song === song)
                #expect(chart.notes.count == templateChart.safeNotes.count)
                #expect(chart.notes.allSatisfy { $0.chart === chart })
            }

            #expect(service.bestScore(for: easy) == 204_310)
            #expect(service.bestScore(for: medium) == 0)

            let easyAttempts = service.recentAttempts(for: easy)
            #expect(easyAttempts.count == 1)
            #expect(easyAttempts.first?.score == 204_310)
            #expect(easyAttempts.first?.speedMultiplier == 1.0)

            let mediumAttempts = service.recentAttempts(for: medium)
            #expect(mediumAttempts.count == 1)
            #expect(mediumAttempts.first?.score == 96_420)
            #expect(mediumAttempts.first?.speedMultiplier == 0.75)
        }
    }
}
