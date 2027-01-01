# VIRGO-43 — Toybox Scores screen

2026-12-31 · Proposed · [VIRGO-43](https://app.plane.so/cwchanap/browse/VIRGO-43/) (was HPA-1023) · Roadmap VIRGO-34 · [Implementation plan](../plans/2026-12-31-virgo-43-toybox-scores.md)

Baseline: main `22b6ccb`. All blockers are merged: VIRGO-35, VIRGO-36, VIRGO-49 and the song sheet VIRGO-39 (PR 80).

Design source, all attached to the ticket:

- **Update board (2026-12-19):** five attempts at 1280 × 832, Light and Dark. It wins where boards differ.
- **States board (2026-12-31, `virgo-43-scores-states`):** drawn for this plan. Ten attempts, practice runs only, no attempts, no scores, an unplayable chart, the default Mac window, iPad portrait, 520pt and 390pt.
- **Earlier board (2026-12-12):** history only.

The boards decide layout, not numbers.

## Goal and scope

Replace Library and its two pushed score screens with one Scores screen: songs on the left, the selected chart's history on the right.

In scope:

1. The song list and the detail: header, difficulty switch, best score, bar strip, attempts table.
2. Both empty states, and the narrow layout with a back button.
3. The song sheet's trophy control opens Scores on that chart.
4. Play from Scores, returning to the same chart afterwards.
5. Removing Library, `SongScoresView`, `ChartScoresView` and the song sheet's own scores sheet.

Non-goals:

- Trends, filters, sorting, or search in Scores.
- Deleting songs or attempts here. Delete already left this screen with VIRGO-39.
- Changing how many attempts are kept (ten) or how the best is ranked. The only storage change is decision 1.
- Remembering the selected song after a restart.
- Security hardening and rare edge cases.

## Findings that shape the design

**1. Returning from gameplay would land on Songs.** Opening a chart replaces the whole tab shell, and the shell always starts on Songs. That was fine while Songs was the only way into gameplay. A player who presses Play in Scores should come back to the attempt they just made. So `ContentView` now owns the selected destination and the Scores selection, and both survive gameplay. The trophy control needs the same thing.

**2. A run can end at 100% without counting for Best.** Its speed was changed on the way. The app knows this when the run ends, but saves only the final speed, so Scores would list it as an ordinary 100% run, possibly above the best score. See decision 1.

**3. "Slowed" is not the whole story.** Speed goes from 25% to 150%, and Best counts 100% only. A 125% run does not count either, and "Slowed" would be wrong for it. See decision 2.

## Decisions that go past the ticket

**1. An attempt also saves whether it was played at full speed throughout.** The ticket says storage does not change. Hapadona approved this exception on 2026-12-31. It is one yes/no value on `ScoreRecord`, which the save call already receives. It defaults to yes, so existing data should open without migration code (the plan tests this), and older mixed-speed runs keep reading 100%.

Hapadona's review of 2027-01-01 added a second yes/no value: whether the attempt set a new best. The kept scores alone cannot tell the run that set the best from a later one with the same score once the first is pruned. It defaults to no, so attempts saved before it have no trophy; the sticker still shows their best.

**2. The legend says "Practice" instead of "Slowed".** The results screen already calls every run that cannot set a best a practice run.

**3. A song opens on the chart that holds its best score,** so the detail shows the number the player just tapped. Without a best it opens on the first chart with attempts, otherwise on the first chart. "First" follows the song sheet's order: difficulty, then level.

**4. Dashed bars stay, as on the board.** The design rule says dashed means unavailable. In the strip it means "not counted for Best". The rule in `CLAUDE.md` gets this one exception.

## Architecture

| Unit | Responsibility |
|---|---|
| `ContentView` | Owns the selected destination and the Scores selection. Passes Songs a "show scores" action, and Scores the "play" and "pick a beat" actions. |
| `ToyboxAppShell` | Takes the selected destination as a binding. A change from outside behaves like a dock tap: it builds the destination and drops keyboard focus. Paints the Toybox ground for Scores too. |
| `ScoresView` (new) | The screen: picks the state and the layout, loads the content, applies the preview rule. |
| `ScoresContent` (new) | Plain values: one row per song, and the selected chart's detail. Pure and testable. |
| `ScoresDetailView`, `ScoresAttemptStrip`, `ScoresAttemptTable` (new) | Draw the values. They live beside the screen, because nothing else uses them. |
| `ToyboxListDetailFrame` | The caller now owns whether the detail shows, because the trophy control must open it at narrow width. The frame's back row becomes optional, because Scores draws back inside its header. |
| `ToyboxSegmentedControl` | An option can carry a colour dot. |
| `ToyboxSticker.bestScore` | A trophy icon replaces its words. VoiceOver still says "Best score". |
| `ScorePersistenceService`, `ScoreRecord`, `ScoreAttemptSummary` | Carry the full-speed value from decision 1. |

`ToyboxSelectableRow`, the drum ring, the buttons, the empty-state card and the screen header are used as they are.

### The screen draws values, not models

Scores stays mounted behind Songs, where a song can be deleted. Reading a deleted SwiftData model while drawing crashes the app, so Scores follows the song sheet: it copies what it draws, outside rendering.

- **Rows:** ID, title, artist, BPM, tint, whether it has a preview, best score, and whether any chart has attempts. The songs and their order are the ones Songs shows under Downloaded, and both screens share that filter. Only songs without any chart are left out, because they can have no scores.
- **Detail:** the song's charts, and the attempts of the selected chart only.

Scores copies again when it becomes the active destination, when the song list changes, and when the store saves while it is active. A song whose store row is gone is left out. The background delete saves under the lock that the copy holds (`SongStoreLock`), so no song disappears halfway through a copy. That save can take seconds for a song with many notes, so the main thread never waits for it: Scores keeps what it shows and copies again once the delete is saved. At narrow width a song or chart opened meanwhile, from the list or the song sheet, shows then, and the list stays until it does. A difficulty switched inside the detail keeps the detail. Pausing a preview always works. Play and preview check that the chart or song still exists before they use it.

That replaces the save filtering and deleted-chart screens which `SongScoresView` and `ChartScoresView` needed. If the open song disappears, the wide layout falls back to its default selection and the narrow layout returns to the list.

The score states "best", "practice only" and "no attempts" already exist for the song sheet. They move out of `SongSheetContent`, and both screens share them with the score text.

### Navigation

| From | What happens |
|---|---|
| Trophy control in the song sheet | The sheet closes, Scores opens with that song and chart. At narrow width the detail shows |
| Dock | Scores as it was left. The first time, the wide layout selects the first song with attempts, and the narrow layout shows the list |
| A song row | Its chart from decision 3. At narrow width the detail opens |
| Play in Scores | The selected chart starts, as from the song sheet. Leaving gameplay returns to Scores with that chart, and the new attempt is listed |
| Pick a beat | Songs |

The song sheet's own scores sheet goes away, with its Done button and the Escape handling it needed.

### Preview

Same rule as in Songs: a clip never plays without its badge. In Scores the badge belongs to the song in the visible detail, so the clip stops when another song is selected, the narrow layout goes back to the list, or Scores is left. Changing the difficulty does not stop it. Only the ring follows the player's progress, so a playing clip does not redraw the table.

## What the screen shows

### Song list

Ring, title, artist and the highest best score among the song's charts, or a dash. VoiceOver adds "Best score 128,450" or "No best score yet".

### Detail

| Part | Content |
|---|---|
| Header | Ring with preview badge, title up to two lines, artist, round ink Play |
| Switch | Level name and number, with a dot in the level's colour |
| Best score | The trophy sticker. Not shown while the chart has no best |
| Strip | One bar per attempt, oldest first. Height follows the score, the highest bar fills the strip, and a score of 0 still shows a sliver |
| Table | The same attempts, newest first: score, combo, accuracy, speed, played |
| Footnote | "Best counts full-speed runs only." |

| Attempt | Bar | Speed text | Trophy |
|---|---|---|---|
| The best | sun | 100% | yes |
| Other full-speed runs | grape | 100% | no |
| Practice, other speed | dashed, no fill | the speed, muted | no |
| Practice, ended at 100% | dashed, no fill | "Changed", muted | no |

The best row is the attempt that set the chart's best score. An equal score does not set one. If that run is older than the kept attempts, no row and no bar is marked, and the sticker still shows the score. The legend names only the kinds of bar that are present.

"Played" reads "Yesterday", "3 days ago" or "Last week". VoiceOver reads the strip as one sentence, such as "5 attempts, oldest first. Best 128,450. 1 practice run.", and each table row as one element.

### States

| State | Shown |
|---|---|
| No song has attempts, or there are no songs | Only the card "No scores yet" with Pick a beat, instead of list and detail |
| The chart has no attempts | "No attempts yet" with Play, instead of strip and table. The round Play in the header is hidden, so there is one Play |
| The chart cannot be played | The song sheet's pink reason chip under the header, and no Play. Older attempts still show |
| The chart's timing is still being checked | Play is disabled, as in the song sheet |

## Layout

"Height" is the space above the dock.

**List and detail** sit side by side from 800pt. The list takes 30.6% of the width, between 300 and 392pt, which gives the board's 392pt at 1280. Below 800pt the list opens the detail.

**The detail's own width** decides its arrangement:

| Detail width | Switch | Best score | Table |
|---|---|---|---|
| 760pt or more, beside the list | Names and levels | Beside the switch, over the card's edge | Five columns |
| From 600pt otherwise | Names and levels | In the header, left of Play | Five columns |
| Less than 600pt | Names only when names and levels do not fit, then two rows with both | Under the switch | Four columns, with the date under the score |

- Names alone are not used when a song has two charts of the same difficulty. VoiceOver always reads the level.
- When the height is below 560pt, as in the default Mac window, the screen header, ring and paddings are the compact ones. Play, the switch, the strip and the first attempt are then visible without scrolling.
- At narrow width the header, switch and sticker sit on the ground, and the card holds the strip and the table.
- The list and the detail scroll separately. The detail scrolls as a whole, card included, so the sticker and shadows are not cut off.
- Text grows with the system setting. At the accessibility sizes each attempt becomes a block, with combo, accuracy and speed named under the score.

## Key trade-offs

- **`ContentView` knows about the Scores selection.** The alternative is keeping the shell mounted behind gameplay. That would also keep Songs' scroll position, but it changes how gameplay, previews and focus behave for every screen. It is a separate decision.
- **Scores copies all songs' best scores on each reload.** That is one small read per chart, without notes. Paging is not worth it for a personal song list.
- **The trophy control leaves Songs.** Going back to the song takes a dock tap instead of closing a sheet, but there is only one score screen to maintain.
