# VIRGO-37 — Toybox Songs: downloaded grid, search and empty states

2026-12-24 · Proposed · [VIRGO-37](https://app.plane.so/cwchanap/browse/VIRGO-37/) (was HPA-1015) · Roadmap VIRGO-34 · [Implementation plan](../plans/2026-12-24-virgo-37-toybox-songs.md)

Baseline: main `ccfed2c`. Both blockers are done: VIRGO-35 (foundations) and VIRGO-49 (level colours and tints).

Design source, both attached to the ticket:

- **Update board (2026-12-19):** Songs grid and first run, Light and Dark, 1280 × 832. It wins where the two differ.
- **Earlier board (2026-12-12):** still the reference for narrow width and for search with no matches, using the newer colours.

The matching HTML files (`toybox-lite-03-songs.html`, `toybox-03-songs.html`) are only on the old Linear ticket, HPA-1015. The sizes an implementer needs are listed below.

## Goal and scope

Move the Songs screen to Toybox for downloaded songs. It is the first screen to mount the tinted cards, difficulty pads, drum ring preview and confetti that already exist.

In scope:

1. A Songs header: VIRGO sticker, "Pick a beat", the Downloaded / Server switch with counts, and search.
2. A tinted song card at full width and a compact row at narrow width.
3. Two empty states: first run, and search with no matches.
4. Removing the bookmark (button and `Song.isSaved`), the unused `Song.isPlaying`, the row Delete button, and the inline difficulty expansion.
5. The unit and UI tests that depended on any of the above.

Non-goals:

- Server rows, download states, and turning the catalog alerts into inline bars (VIRGO-38). Both alerts stay as they are.
- The song sheet (VIRGO-39). Play opens today's `DifficultyPickerSheet`, unchanged.
- The Library screen, which stays the place to delete a song until VIRGO-39.
- Sorting, filtering, new art, or a data migration. Local development data can be reset.
- Security hardening and rare edge cases.

## Architecture

### Screen structure

`SongsTabView` measures its width once and passes the layout mode down to both lists. Today each list has its own `GeometryReader`; both go.

| Unit | Responsibility |
|---|---|
| `SongsTabView` | Owns the selected source, the search filter and the rule that stops a preview. Composes the header and the active list. |
| `SongsHeader` (new, Songs only) | Title, source switch, Server refresh button, search field. Values and bindings in, no services. |
| `DownloadedSongsView` | Chooses grid, list, first run or no matches. Owns the picker sheet. |
| `ServerSongsView` | Takes the layout mode as a value. Otherwise unchanged until VIRGO-38. |
| `SongCard` (rebuilt) | The full-width card. |
| `SongRow` (new, replaces `DownloadedSongRowWithDelete`) | The narrow row. |

- The selected source becomes a small enum (`downloaded`, `server`) in place of the integer tag.
- Songs-only pieces stay with the screen. No new shared component is needed.
- Shared Toybox pieces get five small changes:
  - `ToyboxSegmentOption` takes an optional accessibility identifier.
  - `ToyboxPreviewAction` takes an optional accessibility identifier, set on the preview button itself. Set from outside, it would land on the wrapper around the button.
  - `ToyboxDrumRing` with a preview can take ready-made BPM text, as the plain ring already can.
  - `ToyboxDifficultyPads` takes a 30pt compact size for the narrow row.
  - `ToyboxConfetti` keeps the centres of all six shapes in the outer eighth of the width on each side, so centred content stays clear. Today two of them sit in the middle.

### Header

The header has three arrangements, chosen by `SongsHeaderLayout.forWidth(_:)`, a pure function next to `SongsLayoutMode`:

- **1040pt or wider:** one line.
- **700 to 1040pt:** the title sits above the switch and the search field, because one line does not fit an iPad in portrait.
- **Below 700pt (list mode):** the compact sticker, a full-width search field, then the switch, as on the narrow board.

In all three:

- **Counts** are the size of each source and do not change while searching. The Downloaded count uses the same filter as the list, so the two always agree.
- The Server refresh button survives as a 56pt round icon button beside the switch, shown only on the Server source. It keeps its identifier and disabled-while-refreshing behaviour.

### Layout

`SongsLayoutMode` keeps its 700pt breakpoint. The downloaded grid gets its own columns: adaptive, 290pt minimum, equal width, 22pt gap, 44pt side padding. That gives 3 columns at 1280 as drawn, 2 at 700 and 4 on a 13-inch iPad in landscape. The Server grid keeps the current columns.

### Song card (full width)

| Part | Value |
|---|---|
| Card | `ToyboxCard(tint:)`, 16pt padding, 26pt radius, 6pt shadow |
| Tint | `ToyboxSongTint.candy(for: song.serverSongId)`, the rule gameplay already uses |
| Ring | regular `ToyboxDrumRing` with its preview badge, BPM text from `PracticeSettingsService.roundedBPMText` |
| Text | title 21 extra bold, artist 15, duration 13, one line each |
| Pads | non-interactive summary, only the charts the song has |
| Play | 52pt round ink button |

- The card has three separate controls: preview, title and Play. Title and Play both open the picker. The card is an accessibility container, so its identifier does not leak onto its children.
- The BPM text is the one gameplay uses, on the card and the row. A song's BPM can be fractional or very large, so converting it to `Int` would show a different number than gameplay, or crash.
- Chart data keeps loading through `loadSongRelationships`. No relationship is read while rendering.
- While a song is being deleted from Library, its card or row is disabled.

### Narrow row

The whole row is one button that opens the picker: compact ring, title, "artist · duration", compact pads and a chevron, on the song's tint with a 22pt radius and 4pt shadow. `ViewThatFits` puts the pads beside the title when the title still gets 120pt, and under the artist line otherwise. The title's ideal width is fixed at 120pt, so its length never decides where the pads go.

The narrow board has **no preview control**, and this follows it. Preview at narrow width comes back with the song sheet (VIRGO-39), which has its own preview button.

### Preview

`AudioPlaybackService` keeps its behaviour: tap to play, tap to pause, tap again to resume.

- **Badge glyph is pause, not stop.** The ticket text says "stop badge", but the board draws pause, `ToyboxPreviewBadge` already ships pause, and the ticket also says playback behaviour is unchanged. The label is "Pause preview of …" to match.
- **Elapsed over total** uses the preview clip's own length. The board's "0:12 / 3:15" shows the song's length, which a short clip would never reach. When paused or idle, the line shows the song's duration again.
- **Equaliser:** an animated `waveform` symbol beside the time, still when Reduce Motion is on.
- **Playback time moves to its own small observable object.** The service publishes `currentTime` ten times a second, and `ContentView` observes the service, so the whole tab shell redraws on every tick. Only the elapsed label will observe the new object. This follows the repository rule on frequently changing published values.
- **Songs without a preview file** show the muted, disabled badge. Today their button only flips an icon and plays nothing. That leaves `PlaybackService` with no caller, so it is deleted with its tests. It was the only code that set `Song.isPlaying`, and no screen reads that, so the property and its `DrumTrack` forward go too. This is one step past the roadmap's "no data model changes apart from `isSaved`", as asked for in the PR 77 review.

**A preview never starts or keeps playing without its badge.** `SongsTabView` applies one pure rule from the moment the badge is tapped, so it also covers a clip that is still loading. It calls the service's `stop()`, which already cancels a pending load, when any of these becomes true:

- the layout is the list
- the Server source is selected
- Songs is no longer the active destination (the shell already provides `isDestinationActive`)
- the search results no longer contain the song whose preview was tapped last

For the last one the screen remembers the tapped song itself. The service only names a song once it plays, which is too late for a clip that is loading.

Scrolling the card out of view does not stop it: the badge is still in the list, one scroll away.

Opening gameplay already stops it in `ContentView`, and that stays.

### Empty states

| Situation | Shown |
|---|---|
| No downloaded songs, with or without search text | First run |
| Downloaded songs exist but none match | No matches |

- **First run:** the existing `kit-hero` image (460pt wide, smaller when space is short) on a light tile in both modes, "No songs yet", and a "Browse server" pill that selects the Server source. `ToyboxConfetti` sits behind it in grid mode only, because in list mode the picture fills the width. The content scrolls in a short window.
- **No matches:** `ToyboxEmptyStateCard` with "No songs match “…”", "Check the spelling, or look on the server." and an outlined "Clear search" button.

### Shell ground

`ToyboxAppShell` paints the old ivory ground behind the dock for every destination. With Songs on the Toybox ground, that would leave an ivory band under it. The shell paints the Toybox ground while Songs is selected and the old ground otherwise. Later screen tickets switch their own destination over, and the closeout ticket (VIRGO-46) removes the choice.

The shell keeps providing the old `VirgoTheme` for every destination until VIRGO-46. The old surface modifier does both jobs today, so swapping it alone would give the Server list dark text on the dark ground wherever no parent sets the theme. The shell also takes an initial destination, `songs` by default, so a hosted test can check any destination's ground.

The dock takes its own row under the destinations instead of a safe-area inset. On iPad a `NavigationStack` ignores an inset added outside it, so the bottom of the Songs, Scores and Settings content ran under the dock.

The Server list still uses the old text styles, now on the Toybox ground, until VIRGO-38. It must stay readable in Light and Dark.

## Key trade-offs

- **Two layouts, card and row, instead of one flexible card.** The boards differ in structure, not only in size.
- **No compatibility work.** `isSaved` goes without a migration, and removed identifiers get no aliases.
- **The seven sample songs have no server ID, so they are yellow in the running app.** Only the bundled Soukyuu song has one, and it is pink. The full range of tints is checked in hosted renders instead of changing the seed data.
