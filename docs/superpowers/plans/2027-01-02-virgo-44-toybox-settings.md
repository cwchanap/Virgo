# VIRGO-44 — Toybox Settings: implementation plan

2027-01-02 · [VIRGO-44](https://app.plane.so/cwchanap/browse/VIRGO-44/) (was HPA-1024) · [Design spec](../specs/2027-01-02-virgo-44-toybox-settings-design.md) · Base main `bd1f1b7`

One PR for the whole ticket. The spec owns the design values and decisions. This file owns the order and the checks. Tests change in the same step as the code they cover, and after each step the app builds and the affected tests pass.

## Steps

### 1. Shared pieces

Nothing on screen changes in this step, except the kick's name in Settings.

- [x] Add `ToyboxDrumPicture` with a gallery section.
- [x] Move `DrumNotationSettingsManager` to its own file and let it reload when the setting changes elsewhere.
- [x] Give the staff positions their player-facing names, remove the unused preview offsets, and rename "Kick Drum" to "Kick".

### 2. Drum notation

- [x] Add `DrumStaffGeometry` with unit tests: one and two staves, the range of three ledger lines, snapping, positions stored outside the range.
- [x] Build `DrumStaffEditor`: drawing, drag, interrupted drag, VoiceOver.
- [x] Rebuild `DrumNotationSettingsView` around it: title row, bar, and reset through `.toyboxConfirmation`.

### 3. Appearance

- [x] Rebuild `AppearanceSettingsView` with the three preview cards.

### 4. The screen

- [x] Add `SettingsSection` and `SettingsLayout`, and rebuild `SettingsView` on `ToyboxListDetailFrame`. Add Light and Dark previews.
- [x] Fit Input into the frame: no own title, back row or ground, stacked sections, and the capture overlay over the detail. Extend its listening tests to section changes, back, and narrowing the window.
- [x] Give Settings the Toybox ground, and remove the shell's choice of ground and the navigation stack around Settings.
- [x] Delete `AudioSettingsView` and the "Soon" rows with their tests.

### 5. UI tests and guidance

- [x] UI tests and helpers find Settings by section identifiers. The test that leaves and re-enters Settings checks the selected section, because the default Mac window and the iPad have no Back there.
- [x] Add a UI test that moves a drum and resets it.
- [x] `CLAUDE.md`: Settings is on Toybox except for Input's content, every destination has the Toybox ground, and the drum picture component exists.
- [x] Run all the checks below. The UI tests ran on the iPad simulator. Their macOS run is still open, because the Mac was in use.

## E2E acceptance criteria (run by an agent)

Live checks run on one platform, an iPad simulator, through XcodeBuildMCP. The agent compares each screenshot with the ticket's boards for layout, colour and hierarchy. Where the spec names a difference from a board, the spec wins.

### A. Automated gates

1. `swiftlint lint` reports no new errors.
2. `VirgoTests` and `VirgoUITests` pass on macOS, run serially with parallel testing off.
3. `ToyboxTypeAccessibilityTests` pass on an iPad simulator (`test_sim`, parallel testing off). This also proves that the iPad build works.
4. `grep -rnE "AudioSettingsView|\"Soon\"|Kick Drum|previewOffset|isToybox" Virgo VirgoTests VirgoUITests --include=*.swift` finds nothing.

### B. Behaviour (macOS unit tests)

1. **Same staff as gameplay:** for every position the editor offers, its distance from the bottom line, in staff lines, equals that of the engraved note head in gameplay. The head shapes match too.
2. **Moving:** dragging the snare from the third line to the third space saves exactly that, leaves the other drums alone, and a newly loaded setting returns it. Dragging far beyond either end stops at the third ledger line.
3. **Interrupted drag:** nothing is saved and the drum is back in place.
4. **Outside the range:** a stored position further out is drawn at the edge, still reaches gameplay, and is not rewritten until that drum moves.
5. **Two windows:** a drum moved through one settings store appears in a second one, and moving another drum there keeps both changes.
6. **Gameplay:** a saved position, read back through the loader that gameplay uses, puts the engraved note on that line. Unit tests always open charts with the default positions, so live step 3 covers the real path.
7. **Reset:** the button changes nothing by itself. Cancel and Escape keep the positions, Reset restores all ten defaults.
8. **VoiceOver:** each drum reads its name and position. Increment and decrement move it one position, save it, and stop at the ends.
9. **Appearance:** each card sets its mode, and exactly one is selected. The stored values are the same as before.
10. **Sections:** the wide layout opens on Input, the narrow one on the list. Back returns to the list. The section survives a visit to another destination and a resize across 800pt.
11. **Input:** MIDI listening starts once when Input is shown and stops once on another section, on back, on leaving Settings and on narrowing to the list. A running key capture is cancelled each time.

### C. Hosted renders (macOS unit tests, PNGs written to `TOYBOX_ARTIFACT_DIR`)

Light and Dark each. The first size is the space above the dock, the second the board's window.

1. **1280 × 744 (832), Drum notation with the snare moving, and Appearance:** match the update board, except for the differences the spec names.
2. **1280 × 744, states 1, 3 and 4** of the states board: match it. Selected rows, cards and shadows are not cut off.
3. **1024 × 452 (540), the default Mac window:** Drum notation at rest and moving matches the states board, without scrolling.
4. **834 × 1106 (1194) and 390 × 756 (844):** match the states board, list and all three sections.
5. **Other widths:** at 320, 520, 799, 800 and 1180pt nothing is wider than the window, names do not overlap, and every drum has a touch area of at least 44 × 44pt.
6. **Drum pictures:** all ten in Light and Dark, with the light tile in Dark.
7. **Large text (iPad simulator, in `ToyboxTypeAccessibilityTests`):** at xxxLarge and at the largest accessibility size nothing is wider than the window at 320, 390, 800 and 1180pt.

### D. Live (XcodeBuildMCP, iPad Pro 11-inch, landscape, Light, then the screenshots again in Dark)

Launch with `-UITesting -ResetState`, tap Start, and tap Settings.

1. Exactly Input, Drum notation and Appearance are listed, and nothing says "Soon". Input is open with its mappings.
2. Tap Drum notation and reset it once, because `-ResetState` keeps settings. `screenshot` matches the states board. Drag the snare up one step: the bar names the third space, and the snare stays there after leaving and reopening Settings.
3. Open Thunder Beat: the sheet shows the snare in the third space. Leave gameplay.
4. Tap "Reset all…", then Cancel: the snare stays. Reset: it is back on the third line, and in a newly opened chart too.
5. In Appearance tap Dark, then visit Songs, Metronome, Scores and gameplay: all are dark. Tap System: the app follows the simulator's setting at once, and again after that setting is switched.
6. Rotate to portrait: Drum notation shows two staves as on the states board, and a drum can be dragged without the page scrolling.

The macOS UI tests cover steps 1, 2 and 4 again in the default Mac window.

## Handoff

The implementation PR lists what differs from the ticket or board on purpose: drums appear on the lines gameplay uses, the range of three ledger lines, two staves where ten drums do not fit, the bar's place in low and narrow windows, the confetti's place, the diamond cowbell, and "Kick" instead of "Kick Drum".
