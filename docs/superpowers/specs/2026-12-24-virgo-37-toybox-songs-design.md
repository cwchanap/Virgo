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
4. Removing the bookmark (button and `Song.isSaved`), the row Delete button, and the inline difficulty expansion.
5. The unit and UI tests that depended on any of the above.

Non-goals:

- Server rows, download states, and turning the catalog alerts into inline bars (VIRGO-38). Both alerts stay as they are.
- The song sheet (VIRGO-39). Play opens today's `DifficultyPickerSheet`, unchanged.
- The Library screen, which stays the place to delete a song until VIRGO-39.
- Sorting, filtering, new art, or a data migration. Local development data can be reset.
- Security hardening and rare edge cases.

## Architecture

### Screen structure

`SongsTabView` measures its width once and passes the layout mode down. Today each list measures itself.

| Unit | Responsibility |
|---|---|
| `SongsTabView` | Owns the selected source and the search filter. Composes the header and the active list. |
| `SongsHeader` (new, Songs only) | Title, source switch, Server refresh button, search field. Values and bindings in, no services. |
| `DownloadedSongsView` | Chooses grid, list, first run or no matches. Owns the picker sheet. |
| `SongCard` (rebuilt) | The full-width card. |
| `SongRow` (new, replaces `DownloadedSongRowWithDelete`) | The narrow row. |

- The selected source becomes a small enum (`downloaded`, `server`) in place of the integer tag.
- Songs-only pieces stay with the screen. No new shared component is needed.
- Shared Toybox pieces get two small additions: `ToyboxSegmentOption` takes an optional accessibility identifier, and `ToyboxDifficultyPads` takes a 30pt compact size for the narrow row.

### Header

- One line when the width is at least 1040pt. Below that the title sits above the switch and the search field, because the single line does not fit an iPad in portrait.
- In list mode it uses the compact sticker, a full-width search field, then the switch, as on the narrow board.
- **Counts** are the size of each source and do not change while searching. The Downloaded count uses the same filter as the list, so the two always agree.
- The Server refresh button survives as a 56pt round icon button beside the switch, shown only on the Server source. It keeps its identifier and disabled-while-refreshing behaviour.

### Layout

`SongsLayoutMode` keeps its 700pt breakpoint. The downloaded grid gets its own columns: adaptive, 290pt minimum, equal width, 22pt gap, 44pt side padding. That gives 3 columns at 1280 as drawn, 2 at 700 and 4 on a 13-inch iPad in landscape. The Server grid keeps the current columns.

### Song card (full width)

| Part | Value |
|---|---|
| Card | `ToyboxCard(tint:)`, 16pt padding, 26pt radius, 6pt shadow |
| Tint | `ToyboxSongTint.candy(for: song.serverSongId)`, the rule gameplay already uses |
| Ring | regular `ToyboxDrumRing` with its preview badge |
| Text | title 21 extra bold, artist 15, duration 13, one line each |
| Pads | non-interactive summary, only the charts the song has |
| Play | 52pt round ink button |

- The card has three separate controls: preview, title and Play. Title and Play both open the picker. The card is an accessibility container, so its identifier does not leak onto its children.
- Chart data keeps loading through `loadSongRelationships`. No relationship is read while rendering.
- While a song is being deleted from Library, its card or row is disabled.

### Narrow row

The whole row is one button that opens the picker: compact ring, title, "artist · duration", compact pads and a chevron, on the song's tint with a 22pt radius and 4pt shadow. When the row is too narrow for four pads beside the title, the pads move under the artist line.

The narrow board has **no preview control**, and this follows it. Preview at narrow width comes back with the song sheet (VIRGO-39), which has its own preview button. Switching from grid to list stops a running preview, so it can never play without a way to stop it.

### Preview

`AudioPlaybackService` keeps its behaviour: tap to play, tap to pause, tap again to resume.

- **Badge glyph is pause, not stop.** The ticket text says "stop badge", but the board draws pause, `ToyboxPreviewBadge` already ships pause, and the ticket also says playback behaviour is unchanged. The label is "Pause preview of …" to match.
- **Elapsed over total** uses the preview clip's own length. The board's "0:12 / 3:15" shows the song's length, which a short clip would never reach. When paused or idle, the line shows the song's duration again.
- **Equaliser:** an animated `waveform` symbol beside the time, still when Reduce Motion is on.
- **Playback time moves to its own small observable object.** The service publishes `currentTime` ten times a second, and `ContentView` observes the service, so the whole tab shell redraws on every tick. Only the elapsed label will observe the new object. This follows the repository rule on frequently changing published values.
- **Songs without a preview file** show the muted, disabled badge. Today their button only flips an icon and plays nothing. That leaves `PlaybackService` with no caller, so it is deleted with its tests. `Song.isPlaying` stays, because the roadmap limits model changes to `isSaved`.

### Empty states

| Situation | Shown |
|---|---|
| No downloaded songs, with or without search text | First run |
| Downloaded songs exist but none match | No matches |

- **First run:** the existing `kit-hero` image (460pt wide, smaller when space is short) on a light tile in both modes, "No songs yet", and a "Browse server" pill that selects the Server source. `ToyboxConfetti` sits behind it. The content scrolls in a short window.
- **No matches:** `ToyboxEmptyStateCard` with "No songs match “…”", "Check the spelling, or look on the server." and an outlined "Clear search" button.

### Shell ground

`ToyboxAppShell` paints the old ivory ground behind the dock for every destination. With Songs on the Toybox ground, that would leave an ivory band under it. The shell paints the Toybox ground while Songs is selected and the old ground otherwise. Later screen tickets switch their own destination over, and the closeout ticket (VIRGO-46) removes the choice.

The Server list still uses the old text styles, now on the Toybox ground, until VIRGO-38. It must stay readable in Light and Dark.

## Key trade-offs

- **Two layouts, card and row, instead of one flexible card.** The boards differ in structure, not only in size.
- **No compatibility work.** `isSaved` goes without a migration, and removed identifiers get no aliases.
- **UI-test songs have no server ID, so they are all yellow in the running app.** Tint variety is checked in hosted renders with IDs instead of changing the seed data.
