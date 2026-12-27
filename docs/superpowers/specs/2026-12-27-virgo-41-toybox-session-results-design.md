# VIRGO-41 — Toybox session results

2026-12-27 · Proposed · [VIRGO-41](https://app.plane.so/cwchanap/browse/VIRGO-41/) (was HPA-1021) · Roadmap VIRGO-34 · [Implementation plan](../plans/2026-12-27-virgo-41-toybox-session-results.md)

Baseline: main `b34bf31`. Both blockers (VIRGO-40 gameplay, VIRGO-49 Toybox refresh) are done. VIRGO-39 (song sheet) is planned but not built. Neither ticket waits for the other.

Design source, all attached to the ticket:

- **Update board (2026-12-19):** the slowed run at full width, Light and Dark. It wins where boards differ.
- **States board (2026-12-27, `virgo-41-session-results-states`):** drawn for this plan. Best run, score not saved, no hits, 834pt, 390pt, and every line that can stand under the score.
- **Earlier board (2026-12-12):** the origin of the best run and not-saved states, in older colours.

The boards decide layout, colour and hierarchy, not numbers. The update board prints 92% accuracy and 87% timing for hits that the scoring engine counts as 98% and 93%, and both boards show best scores that those hits could not reach.

## Goal and scope

Rebuild the results screen in Toybox, show it in the gameplay window instead of a sheet, and let it follow Light and Dark.

In scope:

1. Header, score card, hit breakdown, timing card, two stat tiles, Done and Play again.
2. Three run outcomes (new best, not a best, practice run), and the state where the score could not be saved.
3. One value that holds everything the screen shows, captured when the run ends.
4. Removing the Engraved results components and the scoring code nothing uses any more.

Non-goals:

- Changes to scoring, persistence or the data model.
- Timing charts, history graphs, sharing or export.
- Animation. The accuracy ring no longer sweeps in.
- Keyboard shortcuts for Done and Play again. A drummer who plays on the keyboard is still hitting keys when the results appear.
- Rare edge cases and security hardening.

## Three findings that shape the design

**1. The screen cannot show the counts yet.** The ticket says the session result already has early and late counts. `ScoreEngine` counts them, but `LiveScoreSnapshot`, the value the screen receives, carries only percentages. It gets the two counts instead of the percentages.

**2. "Slowed" is not the same as "ended below 100%".** Whether a run can set a best depends on its speed for the whole run (`sessionAtFullSpeed`). The speed saved with it is only the last one. A run that starts at 75% and ends at 100% is a practice run that ends at "100%". The screen therefore decides by the first fact, and in this one case the speed chip reads "Speed changed". Runs above 100% are practice runs too, as today.

**3. A wrong hit counts as a Miss.** A hit that matches no note adds to the Miss count. So the note total, which must equal the four counts, can be higher than the notes in the chart. That is scoring behaviour and stays as it is.

## Architecture

| Unit | Responsibility |
|---|---|
| `LiveScoreSnapshot` | Exposes `earlyCount` and `lateCount`. The percentages and the tendency go. |
| `SessionResultsContent` (new) | Immutable value with everything the screen shows: song, chart, speed, score snapshot and outcome. Pure mapping to the texts below, no SwiftData and no SwiftUI. |
| `GameplayViewModel` | On completion: read the best score, record the run, build the content. Holds one optional `sessionResults`, plus a `playAgain()` action. |
| `SessionResultsView` (rebuilt) | Draws the content in the two arrangements. Values and two closures in, no service. |
| Results-only pieces | Accuracy ring, hit breakdown and timing split. They live beside the view, because no other screen uses them. |
| `GameplayView` | Lays results over gameplay while `sessionResults` is set, and hides the gameplay column with the shared `toyboxKeptMounted`. |

**One optional value replaces three fields.** Today the view model keeps `isShowingSessionResults`, `sessionScoreSnapshot` and `sessionRecordResult`, which can disagree. `sessionResults` is set while the results show and `nil` otherwise. `resetScoring()` clears it, as it clears the three today.

**The outcome is a closed enum,** so a new best that was not saved cannot be expressed:

```swift
enum Outcome {
    case newBest(previousBest: Int?)
    case standard(best: Int?, saved: Bool)
    case practice(best: Int?, saved: Bool)
}
```

The best score is read before `recordAttempt`, which overwrites it. A stored best of 0 means "none yet" and becomes `nil`. A full-speed run that fails to save is `standard` with the best that still stands, even when its score was higher.

### In place of gameplay, not instead of it

Results cover the gameplay column inside the same `gameplayRoot`. The column stays mounted, but is invisible, disabled and hidden from VoiceOver. This uses the app's own `toyboxKeptMounted(isHidden:)`, because on macOS SwiftUI's accessibility modifiers alone cannot take a hidden scroll view out of the accessibility tree.

Removing it would be simpler to read but worse to use: Play again would have to build the whole sheet again in the 50 ms before the music starts, and the scroll position, row width and loading task would restart. This matches how the sheet works today, where gameplay stays alive underneath.

- The column is bound to the window's size and clipped, as the app shell does with its hidden screens, so a hidden wide sheet cannot widen the results.
- On macOS the modifier hosts the column in its own `NSHostingView`, also while it is visible. The column's subviews read only the colour scheme and the enabled state from the environment, and a hosted test checks gameplay in Light and Dark.
- `gameplayRoot` remains one accessibility container. Results get their own `sessionResults` identifier inside it, beside a hidden ground layer. The unsupported-chart screen already does this, because SwiftUI merges a lone nested container into its parent.
- VoiceOver focus moves to the "Results" title when it appears. The system did this for the sheet.
- Results can no longer be swiped away. Done leaves gameplay and Play again starts a new run, so there is no state with a finished run and no results.
- `playAgain()` calls `restartPlayback()` and then `startPlayback()`. The first resets the position, which the second does not reach when the MIDI kit is missing. Without it, a run ended with Skip to end would leave the playhead at the end.
- If the MIDI kit is missing on Play again, gameplay shows with its existing alert bar. The sheet scrolls only during playback, so it would still show the last row. When results close without playback starting, the sheet's scroll reader therefore goes back to the first row, without animation.

### Removed

- `AccuracyCircleView`, `AccuracyBreakdownChart` and `TimingDeviationView`, which only this screen used.
- `SessionResult`, `ScoreEngine.sessionResult(...)`, the early and late percentages and `TimingTendency`. After this ticket only tests would call them.
- `sessionScoreEngine` on the view model, which exists only for a test.
- `isShowingSessionResults`, `sessionScoreSnapshot` and `sessionRecordResult`, replaced by `sessionResults`.

The Engraved button styles stay for VIRGO-39 and the closeout (VIRGO-46).

## What the screen shows

**Header:** compact drum ring with the chart's own BPM and the song's tint, "Results", song and artist, level chip, speed chip. The speed chip reads "100% speed", "75% speed · 105 BPM" or "Speed changed". Its numbers come from the same formatting as the gameplay slider.

The speed is the applied one (`lastAppliedSpeedMultiplier`), not the slider's setting, which runs ahead of it by the debounce. The view model reads the applied speed and `sessionAtFullSpeed` once at completion, and passes the same two values to `recordAttempt` and to the results. The chip can then never disagree with the saved attempt.

**Under the score:**

| Run | Sticker | Line |
|---|---|---|
| Full speed, new best | New high score! | "Previous best 128,450" |
| Full speed, first best on this chart | New high score! | None |
| Full speed, not a best | – | "Best 128,450", or none if there is no best |
| Practice run | – | Chip "Practice run · best stays 128,450" |
| Practice run, no best yet | – | Chip "Practice run · no best yet" |
| Full speed, not saved | – | "Best 128,450", or none if there is no best, plus the pink bar at the top. Never "Previous best" |
| Practice run, not saved | – | The practice chip, plus the pink bar at the top |

"Previous best" is used only when it was beaten. Beside a lower score it would read as if the best had changed.

**Hit breakdown:** one bar per judgment. Its length is the count over the note total. A count above zero always shows at least a small fill, and zero shows none.

**Timing:** the average is rounded to whole milliseconds first, and the rounded number decides the text: "8 ms late", "8 ms early", or "On the beat" at zero. With no timed hits it reads "No hits". The split bar compares early with late hits only. A hit exactly on the beat is in neither, so the bar is empty whenever both counts are zero, also when every hit was exact.

**Tiles:** Max combo, and Timing (the old "Quality"). Accuracy and Timing keep the rounding of the gameplay header, so both screens agree.

**Not saved:** the shared alert bar, "Score not saved", "Something went wrong while saving. This result won't appear in Scores."

VoiceOver reads the ring, each judgment row, the timing card and each tile as one sentence with its number.

## Layout

| Width | Arrangement |
|---|---|
| 1000pt or wider | The board: 400pt score card on the left, the other cards on the right |
| Below 1000pt | One column. In the score card the ring stands beside the score |

- Done and Play again stay fixed at the bottom. Everything above them scrolls when it does not fit, for example with the alert bar on a small iPad in landscape or with large text.
- When there is room, the cards fill the height as on the board. In very large windows the content stops at 1360 × 700pt and is centred.
- The header takes the widest form that fits, at any text size: the chips beside the song name, then the chips under it, then the sticker under the chips. Below 700pt it is always the last one, and the sticker shrinks when even the full width is too narrow. Long titles are cut with an ellipsis, and long scores shrink to fit.
- On narrow windows the average timing gets smaller, then leaves out "on average", and the early and late counts leave out "hits", so no number is cut.
- Text grows with the system setting up to a limit, so nothing gets wider than the window: the largest standard size (xxxLarge) below 700pt, and the second accessibility size from there on.

Shared components are reused. `ToyboxProgressBar` gets a fill colour and a smallest visible fill, and `ToyboxStatTile` gets the board's large size. Both keep today's look by default. Chips keep the app's 32pt height, not the board's 26pt.

## Key trade-offs

- **Gameplay stays in memory under the results,** as it does today, in exchange for an instant Play again.
- **One breakpoint.** iPad portrait uses the one-column layout at a larger size instead of a third arrangement.
- **"Speed changed" only covers runs that end at 100%.** A run that goes from 75% to 50% shows 50%, which is what is saved. Showing each speed would need new tracking.
- **The saved speed of such a run is still 100%.** VIRGO-43 will show it in Scores and should know this.
- **For piano (VIRGO-33),** which will also need results: the view takes a plain value, so a second source can fill it. Nothing is built for it now.
