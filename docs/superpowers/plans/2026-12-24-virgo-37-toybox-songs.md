# VIRGO-37 — Toybox Songs: implementation plan

2026-12-24 · [VIRGO-37](https://app.plane.so/cwchanap/browse/VIRGO-37/) (was HPA-1015) · [Design spec](../specs/2026-12-24-virgo-37-toybox-songs-design.md) · Base main `ccfed2c`

One PR for the whole ticket. The spec owns the design values and decisions. This file owns the order and the checks. Tests change in the same step as the code they cover, and each step leaves the app building.

## Steps

### 1. Remove what goes away

- [ ] Delete `Song.isSaved`, its `DrumTrack` forward, the bookmark buttons, and the save callback from `ContentView` down. Update the tests and fixtures that set it.
- [ ] Delete the row and card Delete buttons and the "Delete Failed" alert from Songs. Library keeps its own delete.
- [ ] Delete the inline difficulty expansion and `expandedSongId`. `DifficultyExpansionView` stays, because the picker sheet uses it.

### 2. Preview state

- [ ] Move the playback time out of `AudioPlaybackService`'s published values into its own observable object. Existing service tests keep their meaning.
- [ ] Map each song to idle, playing or disabled, using `ContentStartupPolicy.shouldUsePreviewPlayer` as the one rule for "has a preview".
- [ ] Delete `PlaybackService`, its tests and its wiring.

### 3. Shared pieces

- [ ] `ToyboxSegmentOption`: optional accessibility identifier.
- [ ] `ToyboxDifficultyPads`: compact 30pt size, shown in the gallery.
- [ ] `ToyboxAppShell`: Toybox ground while Songs is selected. Extend the existing dock-inset raster test to cover Songs and one other destination.

### 4. Header and layout

- [ ] Add `SongsHeader` and the source enum, and measure the width once in `SongsTabView`.
- [ ] Add the downloaded grid's columns next to `SongsLayoutMode`. Leave the Server columns alone.
- [ ] Move the screen to the Toybox ground. Keep the Server list and the two catalog alerts working as today.

### 5. Card and row

- [ ] Rebuild `SongCard` and add `SongRow`, per the spec.
- [ ] Keep the per-song identifier prefixes for the card, its open button and the row. Preview and Play get separate identifiers and labels.
- [ ] Stop a running preview when the layout changes from grid to list.

### 6. Empty states

- [ ] First run with the kit picture, confetti and Browse server.
- [ ] No matches with Clear search.

### 7. UI tests and guidance

- [ ] Point the source-switch helpers at the new identifiers, and read counts from the switch instead of the old "songs available" text. Every helper and suite that used that text changes here.
- [ ] Remove the row-delete test. The Library delete test stays, and VIRGO-39 adds the new one.
- [ ] Replace the playback test, which relied on a button that played nothing, with a check that Preview and Play are separate: Play opens the picker, and Preview is enabled only for a song with a clip.
- [ ] Add tests for Browse server and for no matches followed by Clear search.
- [ ] `CLAUDE.md`: drop `PlaybackService`, and note that Songs is on Toybox and how the shell picks its ground.

## E2E acceptance criteria (run by an agent)

Live checks run on one platform, an iPad simulator in landscape, through XcodeBuildMCP. Tooltips are macOS only, so hosted macOS tests cover them. The agent compares each screenshot with the ticket's boards.

### A. Automated gates

1. `swiftlint lint` reports no new errors.
2. `VirgoTests` and `VirgoUITests` pass on macOS, run serially with parallel testing off.
3. The iPad simulator build succeeds (`build_sim`).
4. `grep -rn "isSaved\|toggleSave\|[Bb]ookmark" Virgo VirgoTests VirgoUITests --include=*.swift` finds nothing.

### B. Hosted renders (macOS unit tests, PNGs written to `TOYBOX_ARTIFACT_DIR`)

1. **Grid at 1280 × 832, Light and Dark**, with songs whose IDs give all six tints and one song previewing. Compared with the update board:
   - three equal columns
   - card fill and ring match the song's tint, and each tint equals `ToyboxSongTint` for that ID
   - pads in level colours, only for existing charts
   - the previewing card has the ink pause badge, the equaliser and the elapsed time
2. **Widths 834, 520 and 375, Light and Dark.** At 834 the header is on two lines and nothing is clipped. At 520 the list matches the narrow board with the new tints. At 375 the pads sit under the artist and all text stays inside the row.
3. **First run and no matches, Light and Dark.** The kit sits on a light tile, and no confetti shape touches the text or the button.
4. **Accessibility:** Preview and Play expose different labels, and each tooltip equals its label. The title button names the song.
5. **State rules:** first run wins when there are no downloaded songs, even with search text. Counts do not change while searching.
6. **Redraws:** a playback-time change does not notify observers of `AudioPlaybackService`.

### C. Songs, live (XcodeBuildMCP, Light, then again in Dark)

1. Launch with `-UITesting -ResetState -appearanceMode light` and tap through Start. `snapshot_ui` shows the switch with a Downloaded count of 8 and no Delete or bookmark control.
2. `screenshot`: header, cards and dock match the update board, with the same ground behind the dock as behind the grid. Seeded sample songs are all yellow, as the spec explains.
3. Search "Thunder". One card remains and the count stays 8. Tap its title: the picker opens. Close it, tap Play: the same picker opens.
4. The Thunder Beat preview button is disabled. Clear the search and find the bundled Soukyuu song, the only seeded song with a clip. Tap its preview: the badge turns to pause and the time advances between two snapshots. Tap again: the speaker badge and the song duration come back.
5. Search "polka": the no-matches card appears. Tap Clear search: all songs return.
6. Select Server. The refresh button and the current Server content are there and readable. Switch to Metronome and back: the source and search text are kept.

### D. First run, live (Light and Dark)

1. Launch with `-UITesting -ResetState -SkipSeed`. The kit picture, "No songs yet" and Browse server are shown, and the Downloaded count is 0.
2. `screenshot` matches the first-run board, with the ticket's light tile in Light as well.
3. Tap Browse server: the Server source is selected.

## Handoff

The implementation PR lists the four places where the result differs from the ticket or board on purpose: the pause glyph, the clip length as the total, no preview at narrow width until VIRGO-39, and the light tile in Light.
