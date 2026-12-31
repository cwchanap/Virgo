# VIRGO-43 — Toybox Scores screen: implementation plan

2026-12-31 · [VIRGO-43](https://app.plane.so/cwchanap/browse/VIRGO-43/) (was HPA-1023) · [Design spec](../specs/2026-12-31-virgo-43-toybox-scores-design.md) · Base main `22b6ccb`

One PR for the whole ticket. The spec owns the design values and decisions. This file owns the order and the checks. Tests change in the same step as the code they cover, and after each step the app builds and `VirgoTests` passes.

## Steps

### 1. Shared pieces

Nothing on screen changes in this step.

- [ ] Save the full-speed value with each attempt and pass it through to the attempt summary (spec, decision 1). Skip this if Hapadona decides against it.
- [ ] Add the colour dot to `ToyboxSegmentedControl`, and the trophy icon to the best-score sticker. Update the gallery.
- [ ] Let the caller of `ToyboxListDetailFrame` own whether the detail shows, and make its back row optional. Update the gallery and its tests.
- [ ] Move the score states and the score text out of `SongSheetContent`, so that the song sheet and Scores share them.

### 2. Content

- [ ] Add `ScoresContent` with unit tests: rows, default selection, the chart a song opens on, the kind of each attempt, the best row, the strip's sentence.

### 3. The screen

- [ ] Build `ScoresView` with its detail, strip and table, in the three detail arrangements, the short and narrow layouts and all states. Add Light and Dark previews.
- [ ] Load outside rendering, and reload on the three triggers in the spec.
- [ ] Apply the preview rule, and check the chart's timing before Play is enabled.

### 4. Switch over

- [ ] Move the selected destination from `ToyboxAppShell` to `ContentView`, next to the Scores selection. Paint the Toybox ground for Scores.
- [ ] Point the song sheet's trophy control to Scores. Remove the scores sheet, its state object, its Done button and the Escape guard for it.
- [ ] Return to the destination that gameplay was started from.
- [ ] Delete `LibraryView`, `SavedSongRow`, `SongScoresView`, `ChartScoresView`, `ScoreAttemptRow` and `DifficultyPips` with its scale, which only they use. Remove the tests that only covered them. Move the deletion tests in `SongScoresViewAfterDeleteTests` to the new screen, and rename the files and suites named after Library.

### 5. UI tests and guidance

- [ ] Update the UI test helpers: Scores is found by an accessibility identifier instead of "Downloaded Songs", and `library-song-row-` becomes a Scores identifier.
- [ ] Rewrite the two UI tests that open scores: the song sheet's trophy controls, and deleting a song whose scores are open. The seeded Thunder Beat attempts stay as they are.
- [ ] `CLAUDE.md`: Scores is on Toybox, draws copied values, and is where the trophy control leads. `ContentView` owns the destination. Dashed bars are the one exception to the dashed rule. The passages about Scores on the old ground and about the scores sheet go.
- [ ] Run all the checks below.

## E2E acceptance criteria (run by an agent)

Live checks run on one platform, an iPad simulator, through XcodeBuildMCP. The agent compares each screenshot with the ticket's boards for layout, colour and hierarchy. Where the spec names a difference from a board, the spec wins.

### A. Automated gates

1. `swiftlint lint` reports no new errors.
2. `VirgoTests` and `VirgoUITests` pass on macOS, run serially with parallel testing off. `VirgoTests` also passes with `-testRegion DE`.
3. `ToyboxTypeAccessibilityTests` pass on an iPad simulator (`test_sim`, parallel testing off). This also proves that the iPad build works.
4. `grep -rnE "LibraryView|SavedSongRow|SongScoresView|ChartScoresView|ScoreAttemptRow|SongSheetScores\b|SongSheetScoresState|DifficultyPips|library-song-row|chartScoresDoneButton|Downloaded Songs" Virgo VirgoTests VirgoUITests --include=*.swift` finds nothing.

### B. Behaviour (macOS unit tests)

1. **Rows:** the songs and order match Downloaded in Songs. A song with bests of 90 and 120 on two charts shows 120. One with only practice runs shows a dash.
2. **Selection:** a song opens on the chart with its best score, without one on the first chart with attempts, and otherwise on its first chart. The wide default is the first song with attempts.
3. **Attempts:** the strip and table hold the same attempts, at most ten, oldest first and newest first.
   - A full-speed run equal to the best has the trophy. With two equal ones, only the older has it.
   - With the best run pruned, no row or bar is marked and the sticker still shows the best.
   - Runs at 75% and 125%, and one that changed speed and ended at 100%, are practice runs. The last one reads "Changed" and never has the trophy, also when its score equals the best.
4. **Saving:** a run whose speed changed and ended at 100% is saved as not full speed, and a plain 100% run as full speed. A store file written before this change still opens and keeps its attempts.
5. **Empty states:** no songs, and songs without attempts, give "No scores yet". Pick a beat selects Songs. One practice run anywhere gives the list. A chart without attempts gives "No attempts yet" and exactly one Play.
6. **Play:** Play passes exactly the selected chart. An unplayable chart shows its reason and no Play, and one still being checked has a disabled Play.
7. **From the song sheet:** the trophy control closes the sheet and selects Scores with that song and chart, also when Scores was never opened before and when it was left on another song. At 390pt the detail shows.
8. **After gameplay:** with a chart started from Scores, leaving gameplay shows Scores with the same chart, and an attempt recorded meanwhile is listed. Started from Songs, it returns to Songs.
9. **Deleting:** with a song open in Scores behind Songs, deleting it and redrawing does not crash. Scores then shows its default selection, or the list at narrow width. Deleting the last song with attempts shows "No scores yet". A deleted chart never reaches Play or preview.
10. **Preview:** a clip started in Scores stops when another song is selected, on back at narrow width, and when Scores is left. It goes on when the difficulty changes. A clip that is still loading follows the same rules.
11. **Accessibility:** each song row reads its best score, the strip is one element with its sentence, each attempt is one element, and Play, preview and back name what they act on, with equal tooltips.

### C. Hosted renders (macOS unit tests, PNGs written to `TOYBOX_ARTIFACT_DIR`)

Light and Dark each. The first size is the space above the dock, the second the board's window.

1. **1280 × 744 (832), five attempts:** matches the update board, except for the legend's word.
2. **1280 × 744, states 1 to 5** of the states board: match it. The sticker and shadows are not cut off.
3. **1024 × 452 (540), the default Mac window:** matches the states board. Play, the switch, the strip and the first attempt are visible without scrolling.
4. **834 × 1106 (1194), 520 × 744 (832) and 390 × 756 (844):** match the states board, list, detail and empty states.
5. **Long content:** a long title, a seven-digit score, a four-digit combo, six charts and two charts of the same difficulty, at 320, 700, 800 and 1180pt: nothing is wider than the window or overlaps.
6. **In the shell:** the band behind the dock has the Toybox ground for Songs, Metronome and Scores, and the old ground for Settings.
7. **Large text (iPad simulator, in `ToyboxTypeAccessibilityTests`):** at xxxLarge and at the largest accessibility size, nothing is wider than the window at 320, 390, 799, 800, 834 and 1180pt.

### D. Live (XcodeBuildMCP, iPad Pro 11-inch, landscape, Light, then the screenshots again in Dark)

Launch with `-UITesting -ResetState`, tap Start.

1. Tap Scores in the dock. Thunder Beat is selected on Easy, with 204,310 in the row, on the sticker and in one attempt with the trophy. `screenshot` matches the update board's layout.
2. Tap Medium: 96,420 at 75%, a dashed bar, no sticker. Tap a song without attempts: "No attempts yet" with Play.
3. In Songs, open Thunder Beat's sheet and tap Medium's trophy control: the sheet closes and Scores shows Thunder Beat on Medium. No Done button and no second sheet appears.
4. Tap Play: gameplay opens for Medium. Leave gameplay: Scores is still on Thunder Beat, Medium.
5. In Songs, delete Thunder Beat from its sheet, then tap Scores: the app does not crash and shows "No scores yet", because the other seeded songs have no attempts. Pick a beat goes to Songs. No Delete button was seen in Scores.
6. Relaunch with `-UITesting -ResetState` and rotate to portrait: Scores matches the states board at 834pt.

The macOS UI tests cover steps 1, 3, 4 and 5 again in the default Mac window.

## Handoff

The implementation PR lists what differs from the ticket or board on purpose: the full-speed value saved with each attempt (if approved), "Practice" instead of "Slowed", the chart a song opens on, the sticker's place at medium widths, the hidden header Play when a chart has no attempts, and the return to Scores after gameplay.
