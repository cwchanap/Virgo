# VIRGO-39 — Toybox song sheet: implementation plan

2026-12-25 · [VIRGO-39](https://app.plane.so/cwchanap/browse/VIRGO-39/) (was HPA-1017) · [Design spec](../specs/2026-12-25-virgo-39-toybox-song-sheet-design.md) · Base: main at `b34bf31`, with VIRGO-38 (PR 79) merged

One PR for the whole ticket. The spec owns the design values and decisions. This file owns the order and the checks. Tests change in the same step as the code they cover, and after each step the app builds and `VirgoTests` passes.

## Steps

### 1. Shared pieces

- [ ] Add the large size to `ToyboxDrumRing`, with its preview badge, and show it in the gallery.
- [ ] Add one shared sheet presentation with the spec's floating and filled styles, sized to content where the system supports it. Use it for `toyboxConfirmation`, whose card drops its outline and shadow in the filled style.
- [ ] Check a really presented sheet on macOS and on iPad before building on it. A hosted render is not enough, because it draws the view in a plain window. A platform that does not draw a clear sheet uses the filled style. Note this in the PR.

### 2. Practice state

- [ ] Add the short reason to `RhythmDiagnosticPresentation`, naming every diagnostic and with no `default`.
- [ ] Move `ChartPracticeState` to its own file and build the chip text there. Test every timing-fatal code, with and without a bar number, and a chart without a diagnostic.
- [ ] Make `ChartPracticeStateLoader` check that the chart still exists, before it reads it and after it waits.
- [ ] Remove `badgeTitle` with the old row in step 3. The long reason and the VoiceOver explanation do not change.

### 3. The sheet

- [ ] Add `SongSheetContent` with unit tests: sort order, the three score states (a best score wins, also without saved attempts), and grouping of large scores.
- [ ] Build `SongSheetChartRow` and `SongSheet` with the regular and compact layouts, and the small flow layout for the header chips. No drawing code reads a `Song` or `Chart`.
- [ ] Present it from `SongsTabView` for cards and rows, and extend the preview rule to the sheet of the previewed song.
- [ ] Delete `DifficultyPickerSheet`, `DifficultyExpansionView`, `ChartSelectionCard` and `SongRowComponents.swift`, which only points to them. Move the tests that check that an unplayable chart cannot start to the new row.
- [ ] Present scores once from `SongSheet`, with a Done button on that sheet and not in `ChartScoresView`.

### 4. Delete

- [ ] Wire confirm, deleting, success and failure in the sheet. While deleting, block the system's own dismissal too. Stop the song's clip when the delete starts.
- [ ] Use the spec's confirm message, and point the missing-audio notice to the song sheet instead of Scores, with the two tests that expect the old text.
- [ ] Remove the delete notice from `ServerSongService`, and the delete button, hidden-song set and service input from `LibraryView`. Remove the `isDeleting` inputs of the card and rows, and the unused button style.
- [ ] Keep a copy of the title in `SongScoresView`.

### 5. UI tests and guidance

- [ ] Seed two attempts with different scores for Thunder Beat in `-UITesting` runs: a full-speed one on Easy and a 75% one on Medium. Save them through `ScorePersistenceService.recordAttempt`, because a bare `ScoreRecord` does not set the best score. The scores chips can then be tested without playing a song.
- [ ] Update the shared UI test helpers: wait for the sheet's close button instead of "Select Difficulty", let the macOS fallback for a difficulty match the exact label "Play Easy", and find the trophy chip by "Show scores for Easy" instead of clicking to the right of Play, where the chip no longer is.
- [ ] UI tests: open and close the sheet, open both charts' scores, and delete with confirm. The scores test expects Easy's seeded score at 100% speed, goes back with Done, then expects Medium's own score at 75% speed. It replaces the check for "No attempts yet". They attach screenshots of the open sheet and the open confirm. The delete test replaces `testLibraryDeleteButtonRemovesDownloadedSong` and its helper.
- [ ] `CLAUDE.md`: the song sheet is on Toybox, it draws copied values because it deletes its own song, and it is the only place to delete a song.

## E2E acceptance criteria (run by an agent)

Live checks run on one platform, an iPad simulator in landscape, through XcodeBuildMCP. The one exception is how the system draws the sheet itself, which differs per platform, so the macOS UI tests' screenshots are checked too. Hosted macOS tests cover tooltips and narrow width. The agent compares each screenshot with the ticket's boards.

### A. Automated gates

1. `swiftlint lint` reports no new errors.
2. `VirgoTests` and `VirgoUITests` pass on macOS, run serially with parallel testing off.
3. The iPad simulator build succeeds (`build_sim`).
4. `grep -rnE "DifficultyPickerSheet|DifficultyExpansionView|ChartSelectionCard|badgeTitle|difficultyPickerDoneButton|libraryDeleteButton|savedSongDeleteButton|DestructiveCompactButtonStyle|Select Difficulty" Virgo VirgoTests VirgoUITests --include=*.swift` finds nothing.

### B. Behaviour (macOS unit tests)

1. **Reasons:** every timing-fatal code gives a short reason from the spec's table. An unsupported time signature in the 34th bar gives "Can't play: odd time signature in bar 34".
2. **Play:** Play passes exactly that row's chart. An unplayable row has no Play control, and one that is still being checked cannot be pressed.
3. **Confirm:** the message is the one in the spec and promises no download. With a song that has scores, Cancel never calls delete, and the song, its best score and its attempts are still in the store.
4. **Delete succeeds:** the song and its charts leave the store and the sheet closes. Redrawing the sheet after the song is gone does not crash, also when a timing check was still waiting. Deleting the only song ends on the first-run screen.
5. **Delete fails:** with a store that refuses to save, the sheet stays open with the alert bar, the song stays, and no notice is added above the lists. A download without its BGM or preview still adds its notice, which points to the song sheet and names the score loss. A second try with a working store succeeds.
6. **While deleting:** with the delete held, Close, Play, preview and the trophy chip are all disabled and only one delete runs. In a really presented macOS sheet, Escape does not close it. After a failed delete, Escape closes it.
7. **Preview:** the existing preview tests still pass. New cases: in the list layout a clip started in the sheet plays, and stops when the sheet closes. In the grid it keeps playing after the sheet closes. A clip that is still loading follows the same rules. With song A's clip playing and song B's sheet open, changing to the narrow list stops A. A clip, playing or loading, stops when its song's delete starts, before the delete finishes.
8. **Scores behind the scenes:** with a song's score list mounted, delete the song and redraw. It shows "No charts available" and does not crash.

### C. Hosted renders (macOS unit tests, PNGs written to `TOYBOX_ARTIFACT_DIR`)

1. **Full width, Light and Dark,** with a best score, a second best score, an unplayed chart and an unplayable one: matches the update board.
2. **Preview playing, slowed-only, deleting, delete failed, Light and Dark:** matches the states board.
3. **Compact, 390pt, Light and Dark:** matches the states board, with nothing clipped. The longest reason wraps. In one mounted sheet, a row whose timing is still being checked turns into the longest reason: the whole reason shows, and Delete can still be reached.
4. **Long content:** a very long title stops at two lines and does not push Close out. A long genre wraps to a second line of chips. Six charts in a short window scroll, and Delete can still be reached.
5. **Accessibility:** Play, the trophy chip, Close and the preview each name what they act on, and their tooltips equal their labels.

6. **Real macOS sheet:** the screenshots from the macOS UI tests show the song sheet and the confirm as presented by the system. In the floating style the outline and the whole hard shadow are visible with no system panel behind them. In the filled style there is no outline, shadow or clipped edge.

### D. Live (XcodeBuildMCP, Light, then the screenshots again in Dark)

Launch with `-UITesting -ResetState`, tap Start.

1. Tap Thunder Beat's title. The sheet shows two rows, Easy with a best score and Medium with a dash. `screenshot` matches the board. Close returns to the grid.
2. Open it again and tap Easy's trophy chip: the scores show the seeded attempt. Done returns to the sheet. Tap Medium's dash: its own attempt shows, at 75% speed.
3. Tap Play on Medium: gameplay opens for Medium. Leave gameplay: the grid shows with no sheet.
4. Open the bundled Soukyuu song and tap its preview: the badge becomes pause. Close the sheet: the card's badge still shows pause. Pause it there.
5. In Scores, open Hip Hop Foundation's score list and leave it open. Go to Songs, open that song and tap "Delete song…": the confirm matches the board's layout, with the spec's message. Cancel: the song is still there. Tap "Delete song…" again and Delete: the sheet closes and the Downloaded count goes from 8 to 7.
6. Go back to Scores: the app does not crash, the deleted song is not in the list, and no row has a Delete button. Relaunch with `-UITesting -SkipSeed`: the song is still gone.

## Handoff

The implementation PR lists what differs from the ticket or board on purpose: Delete already leaves Scores, the confirm's message, the trophy chip with a dash for slowed-only charts, a sheet that stays open while deleting, the Done button on the scores sheet, and any platform that uses the filled style because it cannot draw a clear sheet.
