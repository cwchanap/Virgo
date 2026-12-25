# VIRGO-39 — Toybox song sheet: difficulty, scores link and delete

2026-12-25 · Proposed · [VIRGO-39](https://app.plane.so/cwchanap/browse/VIRGO-39/) (was HPA-1017) · Roadmap VIRGO-34 · [Implementation plan](../plans/2026-12-25-virgo-39-toybox-song-sheet.md)

Baseline: main **after VIRGO-38 (PR 79) is merged**. The only formal blocker, VIRGO-37, is done. VIRGO-38 rewrites the notices, the alert bar and `SongsTabView`, which this ticket builds on, so the code starts once PR 79 is in.

Design source, all attached to the ticket:

- **Update board (2026-12-19):** the sheet at full width, Light and Dark. It wins where boards differ.
- **States board (2026-12-25, `virgo-39-song-sheet-states`):** drawn for this plan. Preview playing, a chart with scores but no best, deleting, delete failed, and 390pt.
- **Earlier board (2026-12-12):** the delete confirm.

## Goal and scope

Replace the difficulty picker with the Toybox song sheet: pick a difficulty and play, open that chart's scores, preview the song, or delete it.

In scope:

1. The sheet: header, one row per chart, delete.
2. A short plain-words reason for a chart that cannot be played.
3. Delete with confirm, progress and an inline failure. The Delete button in Scores goes away.
4. Preview at narrow width, which VIRGO-37 left for this ticket.
5. The unit and UI tests that depended on the picker or on Delete in Scores.

Non-goals:

- The new Scores screen (VIRGO-43). The trophy chip opens today's `ChartScoresView`.
- Editing song details, deleting one chart, undo.
- Changes to what delete removes, to how scores are kept, or to the rhythm rules that make a chart unplayable.
- Security hardening and rare edge cases.

## Decisions that go past the ticket

**1. Delete leaves Scores now, not with VIRGO-43.** The ticket says the sheet is the only place to delete a song, while VIRGO-43 also lists removing the old button. Keeping both for a while would need two failure messages. Removing it here is a few lines, and VIRGO-43 then has nothing left to do for it.

**2. The trophy chip shows when a chart has attempts, not only when it has a best score.** Best counts full-speed runs only. A chart played only at 75% has saved attempts but a best of 0. The chip then shows a dash, as the Scores list in VIRGO-43 does. Hiding it would read as "never played". A chart without attempts has no chip.

**3. The sheet cannot be closed while it deletes.** Deleting takes a moment, and closing would leave a failure with nowhere to show. This covers the system's own ways to close a sheet (swipe down, Escape) as well as the Close button.

**4. The confirm warns about scores and promises no download.** The board's text names only charts and audio and says the song can be downloaded again. Delete also removes every chart's best score and attempts for good, and the server may no longer have the song. The layout stays as on the board, the message becomes: "This removes the song's charts and audio from this device and permanently deletes its scores."

## Architecture

| Unit | Responsibility |
|---|---|
| `SongsTabView` | Owns which song is open, presents the sheet, and applies the preview rule. Passes play, preview and delete in as closures. |
| `SongSheetContent` (new) | Plain values for one song and its charts, built once when the sheet opens. Pure and testable. |
| `SongSheet` (new, replaces `DifficultyPickerSheet`) | Draws the content. Owns the confirm, deleting and failed states, and which chart's scores are open: one scores sheet for the whole song sheet, not one per row. |
| `SongSheetChartRow` (new, replaces `DifficultyExpansionView` and `ChartSelectionCard`) | One chart: playable or not. |
| `ChartPracticeState` | Moves to its own file, because gameplay uses it too. Builds the chip text, which replaces `badgeTitle`. |
| `RhythmDiagnosticPresentation` | Gains the short reason next to the long one, so all wording for a timing problem stays in one place. |
| `DownloadedSongsView` | Reports which song was opened. No longer owns a sheet. |
| `ServerSongService` | `deleteLocalSong` still returns success or failure. It no longer adds a notice. |

### Why the sheet draws values, not models

Delete removes the song while its sheet is still on screen. Reading a deleted SwiftData model during a redraw crashes the app. So everything the sheet draws is copied when the song is tapped, outside rendering:

- for the song: its ID, title, artist, chips, and whether it has a preview
- for each chart: its ID, difficulty, level, note count, score state, and what is already known about its timing

The score state is one of three: no attempts, attempts without a full-speed best, or a best score.

The sheet never reads the `Song` or `Chart` again to draw, and that includes the preview badge and the trigger that starts a row's timing check. A row keeps its `Chart` only to start it, to open its scores and to check its timing. The timing check first makes sure the chart still exists, and again after it has waited.

Copying up front also means every chart is there from the first frame. A row can still get taller when its timing check ends with a reason that needs its own line. The sheet then grows or scrolls, and no space is reserved for it.

### Why the sheet moves up to `SongsTabView`

- Deleting the last song replaces `DownloadedSongsView` with the first-run screen. A sheet owned by that view would vanish in the middle of its own delete.
- The preview rule lives there, and it now has to know about the sheet.

### Preview

The ring in the sheet uses the same preview action as the song card. The rule from VIRGO-37 stays: a clip never plays without its badge. The open sheet counts as a badge for its own song only, so:

- in the grid, a clip keeps playing when the sheet opens or closes
- in the narrow list, a clip started in the sheet stops when the sheet closes
- with one song's clip playing and another song's sheet open, changing to the narrow list still stops the clip
- when a delete starts, the song's clip stops at once, also one that is still loading, because delete removes the audio file. It does not start again if the delete fails

The sheet shows only the pause badge while playing, with no elapsed time, as on the board.

### Delete

1. "Delete song…" opens the existing `toyboxConfirmation`, laid out as on the board, with the message from decision 4.
2. After Delete, everything else in the sheet is disabled and the button becomes a spinner with "Deleting…".
3. On success the sheet closes. The song leaves the list through the existing query.
4. On failure an alert bar appears above the button: "Couldn't delete *title*." and "The song is still here. Try again." It clears when delete starts again.

Three things follow from deleting outside Scores:

- The Scores tab stays mounted behind Songs, so it can still have the deleted song's score list open. `SongScoresView` reads the song's title while drawing, which would crash. It keeps its own copy of the title and then shows its existing "No charts available".
- The notice for a song that was downloaded without some of its audio tells the user to delete the song in Scores. It now says: "To get it, open the song under Downloaded, choose Delete song… and download it again. Deleting it also erases its scores." This notice stays above the lists. Only the notice for a failed delete goes.
- Cards and rows can no longer be tapped during a delete, so their `isDeleting` input goes, along with Library's delete code and `DestructiveCompactButtonStyle`. The service keeps its guard against deleting twice.

### The reason a chart cannot be played

The long description stays for the gameplay error screen and VoiceOver. The chip gets "Can't play: " plus a short reason, and "in bar N" when the diagnostic names a bar. Only the first timing problem is shown.

The short reason lists every diagnostic by name, without a catch-all, so a new diagnostic does not compile until it has a reason.

| Diagnostic | Short reason |
|---|---|
| Unsupported time signature | odd time signature |
| Malformed time signature | unreadable time signature |
| Conflicting time signatures | conflicting time signatures |
| Malformed, unsupported or conflicting feel | unknown rhythm feel |
| Malformed, nonpositive or conflicting measure length | wrong bar length |
| Too many measures | too many bars |
| Overflow, resolution limit, rhythm-unit limit | timing too complex |
| Unsupported data version, inexact grid, inconsistent saved timing, and the drawing-only diagnostics | unreadable timing |
| No diagnostic at all | unreadable timing |

A chart whose timing is still being checked looks like a normal row with Play disabled, as today.

## Layout

### Sheet

A native `.sheet`, so the system handles focus, VoiceOver and the dimmed background. Its own background is clear, so the card can show its outline and hard shadow. The same presentation is applied to the confirm, which today sits on a system-coloured panel.

The presentation has two styles, and the song sheet and the confirm card both follow it: **floating** (clear sheet, card with outline and hard shadow) and **filled** (the card colour fills the sheet, no outline or shadow). Filled is used in compact width, and on any platform that turns out not to draw a clear sheet.

| Width | Sheet |
|---|---|
| Regular | Card up to 680pt wide, 26pt padding, 32pt radius, 10pt shadow, sized to its content |
| Compact (iPad split view) | The card colour fills the sheet, 16pt side padding, no outline or shadow |

The content scrolls when it does not fit. Sizing a sheet to its content needs iPadOS 18. On iPadOS 17 the default sheet size is used.

### Header

A new large drum ring: 104pt outer, 66pt inner, 23pt BPM text, 38pt badge. Title 36 black, up to two lines. Artist 16. Neutral chips for time signature, duration and genre, which wrap onto a second line through a small flow layout, since the app has none. A 48pt round close button. In compact width: the regular 84pt ring and a 26pt title.

### Chart row

At least 72pt high, 20pt radius, 3pt outline. Rows are sorted by difficulty, then level.

| Part | Playable | Not playable |
|---|---|---|
| Level tile, 52pt | level colour | dashed, muted number |
| Name, 20 extra bold | ink | muted |
| Note icon and count | yes | no |
| Trophy chip, 44pt high | when there are attempts | no |
| Right side | 52pt round ink Play | pink chip with the warning icon and the reason |
| Outline | solid | dashed |

When the row is too narrow, the note count moves under the name, and the reason moves to its own line and wraps.

The number on the tile is the chart's own level, so it can differ from the board's 30, 50, 70 and 90.

### Accessibility

- The sheet's title for VoiceOver is "*title*: choose difficulty".
- Play reads "Play Easy". The trophy chip reads "Best score 204,310. Show scores for Easy.", or "No full-speed score yet. Show scores for Medium." Both have the same tooltip on macOS.
- `chartDifficulty<Level>` and `chartScores<Level>` keep their identifiers. The picker's Done button becomes `songSheetCloseButton`.

The scores sheet that the trophy chip opens gets a Done button. It has none today, so on macOS nothing on screen closes it. The button belongs to the sheet and not to `ChartScoresView`, which the Scores tab also opens with a Back button.

## Key trade-offs

- **A native sheet instead of an overlay drawn by the app.** An overlay would match the board's dimming exactly, but it would have to rebuild focus, Escape and VoiceOver behaviour. The system's dimming may look slightly different.
- **Values are not live.** If something changes a song while its sheet is open, the sheet shows the old values until it is opened again. Nothing in the app does that today.
- **No undo.** The confirm is the safety net, so it says that the scores are gone for good.
