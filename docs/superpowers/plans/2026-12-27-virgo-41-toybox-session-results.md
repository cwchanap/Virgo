# VIRGO-41 — Toybox session results: implementation plan

2026-12-27 · [VIRGO-41](https://app.plane.so/cwchanap/browse/VIRGO-41/) (was HPA-1021) · [Design spec](../specs/2026-12-27-virgo-41-toybox-session-results-design.md) · Base main `b34bf31`

One PR for the whole ticket. The spec owns the design values and decisions. This file owns the order and the checks. Tests change in the same step as the code they cover, and after each step the app builds and `VirgoTests` passes.

## Steps

### 1. Shared components

- [ ] `ToyboxProgressBar`: a fill colour and a smallest visible fill. `ToyboxStatTile`: the large size. Today's look stays the default. The gallery shows the new variants, and their tests cover them.

### 2. The results value

Nothing on screen changes in this step.

- [ ] Add early and late counts to `LiveScoreSnapshot`, beside the old percentages and tendency, which the old results view still reads.
- [ ] Share the percent formatting between the slider's speed readout and the results' speed chip.
- [ ] Add `SessionResultsContent` with its outcome and texts, and unit tests for every row of the spec's table and every timing text.

### 3. Switch to the new screen

One step, because the old view, its sheet and its fields depend on each other.

- [ ] In `GameplayViewModel`, read the best score, the applied speed and the full-speed flag once, use them for both recording and results, then set one optional `sessionResults`. Add `playAgain()`.
- [ ] Rebuild `SessionResultsView` with its results-only pieces, in both arrangements, with previews for each outcome.
- [ ] In `GameplayView`, replace the sheet with results laid over the bounded gameplay column, hidden with `toyboxKeptMounted`, as the spec describes. Give results the `sessionResults` identifier and move VoiceOver focus to the title.
- [ ] In the sheet's scroll reader, go back to the first row when results close without playback starting.
- [ ] Delete everything the spec lists under "Removed", with the tests that only covered it, and move the other tests to `sessionResults`. Keep the `ScoreEngine` tests for counts and average.
- [ ] Add the hosted tests of part C.

### 4. UI tests, guidance and live checks

- [ ] UI tests: the existing flows through results keep passing with the "Done" label. Add one for Play again: results appear, Play again returns to a playing session with no Done button.
- [ ] `CLAUDE.md`: results are on Toybox and cover gameplay in the same window. Remove the lines about the fixed Ink results screen and `SessionResult`.
- [ ] Run all the checks below.

## E2E acceptance criteria (run by an agent)

Live checks run on one platform, an iPad simulator, through XcodeBuildMCP. The agent compares each screenshot with the ticket's boards for layout, colour and hierarchy. Numbers are checked against the scoring engine, never against a board.

### A. Automated gates

1. `swiftlint lint` reports no new errors.
2. `VirgoTests` and `VirgoUITests` pass on macOS, run serially with parallel testing off.
3. The iPad simulator build succeeds (`build_sim`).
4. `grep -rnE "AccuracyCircleView|AccuracyBreakdownChart|TimingDeviationView|[tT]imingTendency|SessionResult\b|sessionResult\(|isShowingSessionResults|sessionScoreSnapshot|sessionRecordResult|sessionScoreEngine|earlyPercentage|latePercentage|QUALITY" Virgo VirgoTests VirgoUITests --include=*.swift` finds nothing.

### B. Behaviour (macOS unit tests)

1. **New best:** on a chart with a best of 1,000, a full-speed run that beats it gives the sticker and "Previous best 1,000", and the store holds the new best. The same on a chart without a best gives the sticker and no line.
2. **Not a best:** a lower score and an equal score both give "Best 1,000" and no sticker.
3. **Practice run:** no sticker at 75% and at 125%, also with a score above the best, and the best in the store does not change. The chip shows the speed and tempo, and the ring keeps the chart's BPM.
4. **Mixed speed:** a run that starts at 75% and ends at 100% is a practice run with "Speed changed". When a 75% run on a 140 BPM chart ends while the slider already says 100% but that speed is not applied yet, the chip reads "75% speed · 105 BPM" and the history holds 0.75. The test sets the two values directly, without a timer.
5. **Not saved:** with a store that refuses to save and a best of 1,000, a full-speed run that would have beaten it shows the alert, no sticker and "Best 1,000", never "Previous best". A practice run shows the alert and its practice chip. Play again starts a new run in both cases.
6. **Numbers agree:** for a run of early, late, exactly timed, missed and unmatched hits, the four counts add up to the note total, and early plus late equals the timed hits that were not exactly on the beat.
7. **Timing texts:** early, late, no hits, and averages of +0.4 and −0.4 ms, which both read "On the beat". When every hit is exactly on the beat, the text is "On the beat" and the split bar is empty.
8. **Play again:** score, combo and position are back to the start, playback runs, and `sessionResults` is `nil`. After Skip to end with a required MIDI kit missing, Play again still puts the position back to the start, playback does not start and the MIDI alert shows.

### C. Hosted renders (macOS unit tests, PNGs written to `TOYBOX_ARTIFACT_DIR`)

1. **1280 × 832, Light and Dark:** the slowed run matches the update board. Best run, not saved and no hits match the states board. The content comes from a real `ScoreEngine` run with the boards' hits (318, 71, 15, 8) and a previous best below its score. The texts read 98% accuracy and 93% timing, the same strings as the gameplay header.
2. **834 × 1194 and 390 × 844, Light and Dark:** the same content matches the states board, with nothing clipped or overlapping.
3. **Tight and large windows:** at 1024 × 700 with the alert bar, and at 320 × 480, the content scrolls and both buttons are fully visible. At 1920 × 1080 the content is centred and does not stretch past the spec's size.
4. **Long content:** a very long title and artist, and a seven-digit score, stay inside their cards at 390 and 1280.
5. **Over gameplay:** in a hosted `GameplayView` with a finished run, no gameplay pixels show, `gameplayRoot` and `sessionResults` are both found, and the gameplay controls are not in the accessibility tree. After Play again they are back, and the sheet view was not created a second time. While playing, the column renders correctly in Light and Dark and is not wider than the window.
6. **Blocked replay:** in a hosted `GameplayView` with a chart of several rows, play until the scroll offset is above zero, skip to the end, and tap Play again with the required MIDI kit missing. The MIDI alert shows, playback is stopped and the scroll view stands at the first row.
7. **Resize under results:** with a timeline chart, resize from 1280 to 834 while results show. The notation settles at its existing 900pt minimum row width before Play again. A new engraving is expected here, unlike in check 5.
8. **Accessibility:** the ring, each judgment row, the timing card and both tiles read as one sentence with their number.

### D. Live (XcodeBuildMCP, landscape, Light, then the screenshots again in Dark)

Launch with `-UITesting -ResetState`, tap Start. Thunder Beat on Easy lasts about seven seconds.

1. Open Thunder Beat, Easy, tap Play and wait. Results fill the window, not a sheet. Nobody played, so Miss reads 45 (all notes of this chart), the other three rows read 0, the average reads "No hits" and there is no sticker. `screenshot` matches the board.
2. `snapshot_ui`: the same counts are listed (0, 0, 0, 45), and no Pause or Play control is.
3. Tap Play again: gameplay shows at once, with a score of 0 and the Pause control. Let it finish: results show again.
4. Tap Done: the Songs screen shows with one dock.
5. Open the same chart, set the speed to 75%, tap Play and wait. The chip shows 75% and three quarters of the ring's BPM, and the line reads "Practice run · no best yet" (or names the seeded best, if VIRGO-39 is merged by then).
6. While results show, rotate to portrait: the one-column layout matches the states board. Tap Play again: the sheet card, the header and the controls fit the portrait width, the first row is visible, and the notation, which is at least 900pt wide, scrolls inside the card.

A best run needs well-timed hits, so B and C cover it instead of the live run.

## Handoff

The implementation PR lists what differs from the ticket or board on purpose: "Best" instead of "Previous best" when it was not beaten, "Speed changed" for mixed runs, 32pt chips, the accuracy ring without its animation, gameplay kept mounted under the results, and numbers that follow the scoring engine where a board's do not (98% and 93% instead of 92% and 87%, and best scores that can be reached).
