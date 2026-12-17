//
//  AppShellPolicyTests.swift
//  VirgoTests
//
//  Behavior owner for the launch-shell decision policies: ContentStartupPolicy,
//  VirgoAppLaunchBehavior, and ReopenPolicy. Consolidated from the campaign
//  AppShellCoverageTests (HPA-583) — no other suite exercised these types.
//

import Testing
import Foundation
import SwiftData
@testable import Virgo

@Suite("App Shell Policy Tests")
struct AppShellPolicyTests {

    // MARK: - ContentStartupPolicy.startupAction

    @Test("startupAction returns clearAndSeed when uiTesting+resetState with no missing fixtures")
    func testStartupActionClearAndSeed() {
        let action = ContentStartupPolicy.startupAction(
            arguments: [LaunchArguments.uiTesting, LaunchArguments.resetState],
            missingFixtureTitles: []
        )
        #expect(action == .clearAndSeed)
    }

    @Test("startupAction returns clearOnly when uiTesting+resetState+skipSeed")
    func testStartupActionClearOnly() {
        let action = ContentStartupPolicy.startupAction(
            arguments: [LaunchArguments.uiTesting, LaunchArguments.resetState, LaunchArguments.skipSeed],
            missingFixtureTitles: []
        )
        #expect(action == .clearOnly)
    }

    @Test("startupAction returns seedIfNeeded when uiTesting and missing fixtures present")
    func testStartupActionSeedIfNeeded() {
        let action = ContentStartupPolicy.startupAction(
            arguments: [LaunchArguments.uiTesting],
            missingFixtureTitles: ["Thunder Beat"]
        )
        #expect(action == .seedIfNeeded)
    }

    @Test("startupAction returns noAction when not in UI testing mode")
    func testStartupActionNoActionWhenNotUITesting() {
        let action = ContentStartupPolicy.startupAction(
            arguments: [],
            missingFixtureTitles: ["Thunder Beat"]
        )
        #expect(action == .noAction)
    }

    @Test("startupAction returns noAction when skipSeed set without resetState")
    func testStartupActionNoActionWhenSkipSeedAndNoReset() {
        let action = ContentStartupPolicy.startupAction(
            arguments: [LaunchArguments.uiTesting, LaunchArguments.skipSeed],
            missingFixtureTitles: ["Thunder Beat"]
        )
        #expect(action == .noAction)
    }

    @Test("startupAction returns noAction when uiTesting but no missing fixtures")
    func testStartupActionNoActionWhenNoMissingFixtures() {
        let action = ContentStartupPolicy.startupAction(
            arguments: [LaunchArguments.uiTesting],
            missingFixtureTitles: []
        )
        #expect(action == .noAction)
    }

    // MARK: - ContentStartupPolicy.shouldImportBundledLocalDTXFixtures

    @Test("shouldImportBundledLocalDTXFixtures returns true for normal launches")
    func testShouldImportBundledLocalDTXFixturesForNormalLaunch() {
        let shouldImport = ContentStartupPolicy.shouldImportBundledLocalDTXFixtures(arguments: [])
        #expect(shouldImport == true)
    }

    @Test("shouldImportBundledLocalDTXFixtures returns false when skipSeed is present")
    func testShouldImportBundledLocalDTXFixturesRespectsSkipSeed() {
        let shouldImport = ContentStartupPolicy.shouldImportBundledLocalDTXFixtures(
            arguments: [LaunchArguments.uiTesting, LaunchArguments.skipSeed]
        )
        #expect(shouldImport == false)
    }

    @Test("startup preparation gate is true only for uiTesting + resetState")
    func testStartupPreparationGateIsTrueOnlyForUITestingAndResetState() {
        // Drives ContentView.isPreparingStartupData / startupPreparationView.
        #expect(ContentStartupPolicy.shouldPrepareBeforeFirstRender(
            arguments: [LaunchArguments.uiTesting, LaunchArguments.resetState]
        ))
        #expect(!ContentStartupPolicy.shouldPrepareBeforeFirstRender(
            arguments: [LaunchArguments.uiTesting]
        ))
        #expect(!ContentStartupPolicy.shouldPrepareBeforeFirstRender(arguments: []))
    }

    // MARK: - ContentStartupPolicy.shouldUsePreviewPlayer

    @Test("shouldUsePreviewPlayer returns true for server-imported song with preview file")
    func testShouldUsePreviewPlayerTrueForDTXImportWithPreview() {
        let song = Song(
            title: "Test Song",
            artist: "Artist",
            bpm: 120,
            duration: "3:00",
            genre: "DTX Import",
            timeSignature: .fourFour,
            isServerImported: true
        )
        song.previewFilePath = "/some/preview.mp3"
        #expect(ContentStartupPolicy.shouldUsePreviewPlayer(for: song) == true)
    }

    @Test("shouldUsePreviewPlayer returns false for non-server-imported song")
    func testShouldUsePreviewPlayerFalseForNonDTXImport() {
        let song = Song(
            title: "Rock Song",
            artist: "Artist",
            bpm: 140,
            duration: "3:30",
            genre: "Rock",
            timeSignature: .fourFour,
            isServerImported: false
        )
        #expect(ContentStartupPolicy.shouldUsePreviewPlayer(for: song) == false)
    }

    @Test("shouldUsePreviewPlayer returns false for server-imported song without preview file")
    func testShouldUsePreviewPlayerFalseForDTXImportWithoutPreview() {
        let song = Song(
            title: "Test Song",
            artist: "Artist",
            bpm: 120,
            duration: "3:00",
            genre: "DTX Import",
            timeSignature: .fourFour,
            isServerImported: true
        )
        #expect(ContentStartupPolicy.shouldUsePreviewPlayer(for: song) == false)
    }

    @Test("shouldUsePreviewPlayer returns true for server-imported song with curated genre and preview file")
    func testShouldUsePreviewPlayerTrueForServerImportedWithCuratedGenre() {
        let song = Song(
            title: "Curated Song",
            artist: "Artist",
            bpm: 120,
            duration: "3:00",
            genre: "Rock",
            timeSignature: .fourFour,
            isServerImported: true
        )
        song.previewFilePath = "/some/preview.mp3"
        #expect(ContentStartupPolicy.shouldUsePreviewPlayer(for: song) == true)
    }

    // MARK: - VirgoAppLaunchBehavior.shouldDisableAnimations

    @Test("shouldDisableAnimations returns true when uiTesting argument present")
    func testShouldDisableAnimationsTrueForUITesting() {
        let result = VirgoAppLaunchBehavior.shouldDisableAnimations(
            arguments: [LaunchArguments.uiTesting]
        )
        #expect(result == true)
    }

    @Test("shouldDisableAnimations returns false when arguments are empty")
    func testShouldDisableAnimationsFalseForEmptyArguments() {
        let result = VirgoAppLaunchBehavior.shouldDisableAnimations(arguments: [])
        #expect(result == false)
    }

    @Test("shouldDisableAnimations returns false when arguments lack uiTesting flag")
    func testShouldDisableAnimationsFalseForOtherArguments() {
        let result = VirgoAppLaunchBehavior.shouldDisableAnimations(
            arguments: [LaunchArguments.resetState]
        )
        #expect(result == false)
    }

    // MARK: - ReopenPolicy.shouldAppKitHandleReopen

    @Test("shouldAppKitHandleReopen returns false when a visible window exists")
    func testReopenPolicyReturnsFalseWhenWindowVisible() {
        // Existing window: delegate activates it itself, so AppKit default is not needed.
        #expect(ReopenPolicy.shouldAppKitHandleReopen(hasVisibleWindows: true) == false)
    }

    @Test("shouldAppKitHandleReopen returns true when no visible window exists")
    func testReopenPolicyReturnsTrueWhenNoWindow() {
        // Regression guard: File > New is disabled, so the only recovery path after
        // the user closes the last window is for SwiftUI's WindowGroup to create one.
        // Returning false here would leave the app running with no usable window.
        #expect(ReopenPolicy.shouldAppKitHandleReopen(hasVisibleWindows: false) == true)
    }

    @MainActor
    @Test("startup snapshot release requires live coverage of seeded rows")
    func testStartupSnapshotReleaseRequiresLiveCoverage() async throws {
        try await TestSetup.withTestSetup {
            let context = TestContainer.shared.context
            let stale = TestModelFactory.createSong(in: context, title: "Stale")
            let replacement = TestModelFactory.createSong(in: context, title: "Replacement")
            let unrelated = TestModelFactory.createSong(in: context, title: "Unrelated")
            try context.save()

            context.delete(stale)

            #expect(!SongRelationshipLoader.isModelAvailable(stale))
            #expect(
                !ContentStartupPolicy.shouldReleaseStartupSongsOverride(
                    liveSongs: [stale],
                    startupSongs: [replacement]
                ),
                "a stale-only live query must not discard the startup snapshot"
            )
            #expect(
                !ContentStartupPolicy.shouldReleaseStartupSongsOverride(
                    liveSongs: [stale, unrelated],
                    startupSongs: [replacement]
                ),
                "unrelated live rows must not stand in for the startup snapshot"
            )
            #expect(
                ContentStartupPolicy.shouldReleaseStartupSongsOverride(
                    liveSongs: [stale, unrelated, replacement],
                    startupSongs: [replacement]
                ),
                "the override may clear once the live query contains its rows"
            )
        }
    }
}
