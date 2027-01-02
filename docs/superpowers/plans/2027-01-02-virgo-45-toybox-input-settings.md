# VIRGO-45 — Toybox Input settings: implementation plan

2027-01-02 · [VIRGO-45](https://app.plane.so/cwchanap/browse/VIRGO-45/) (was HPA-1025) · [Design spec](../specs/2027-01-02-virgo-45-toybox-input-settings-design.md) · Base main `17661b8`

One PR for the whole ticket. The spec owns the design values and decisions. This file owns the order and the checks. Tests change in the same step as the code they cover, and after each step the app builds and the affected tests pass.

## Steps

### 1. Storage and key names

Nothing on screen changes in this step.

- [x] Add `KeyName` and use it in Settings and in gameplay. Gameplay keeps its current names.
- [x] Let `InputSettingsManager` pick up changes from another window and save on top of what is stored. Reset keeps the chosen source.
- [x] Give Input the store that Settings uses, so UI tests have their own mappings.

### 2. Editing

- [x] Let `MIDILearnSession` report a pad that is in use instead of moving it, and remove its message.
- [x] Add `InputMappingEditor` with unit tests for every way listening and a conflict can end.

### 3. The screen

- [x] Build `MIDISourceBar` and `InputMappingRow`, with Light and Dark previews of their states.
- [x] Rebuild `InputSettingsView` with them: one or two columns, reset through `.toyboxConfirmation`, and no Key column on iPad.
- [x] Delete `MappingSections`, `KeyCapturingOverlay` and the two key capture classes. Move their tests to the new owners.

### 4. UI tests and guidance

- [x] Add a macOS UI test that sets, replaces, clears and resets a key. (Compiled, not run yet.)
- [x] `CLAUDE.md`: Input is on Toybox, mappings have their own store in UI tests, and key names have one owner.
- [ ] Run all the checks below.

## E2E acceptance criteria (run by an agent)

Live checks run on macOS, because keys exist only there. The iPad simulator covers the one difference, the missing Key column. The agent compares each screenshot with the ticket's boards for layout, colour and hierarchy. Where the spec names a difference from a board, the spec wins.

### A. Automated gates

1. `swiftlint lint` reports no new errors.
2. `VirgoTests` and `VirgoUITests` pass on macOS, run serially with parallel testing off.
3. `ToyboxTypeAccessibilityTests` pass on an iPad simulator (`test_sim`, parallel testing off). This also proves that the iPad build works.
4. `grep -rnE "KeyCapturingOverlay|MappingSections|InputKeyCapture|lastConflictMessage|Press any key" Virgo VirgoTests VirgoUITests --include=*.swift` finds nothing.

### B. Behaviour (macOS unit tests, with a fake MIDI source)

1. **Same key everywhere:** for `;`, letters, Space, Return, arrows and a function key, a key set in Settings triggers that drum in gameplay. Gameplay's names for the default keys are unchanged.
2. **Set and clear:** a key and a pad can each be set on an empty chip, changed, and cleared. A newly loaded setting returns the result, and the other drums keep theirs.
3. **Conflict:** F on Hi-Hat saves nothing and names Snare. Replace gives Hi-Hat F and leaves Snare without a key. Cancel and Escape change nothing. The same holds for pad 38.
4. **Own key:** pressing the key or pad the drum already has ends listening without a conflict.
5. **Listening ends:** every way listed in the spec ends it, keeps the mapping and leaves no key monitor behind. The pad timeout uses the injected timer.
6. **One at a time:** starting a pad chip while a key chip listens stops the key, and the other way round. Starting any chip during a conflict drops the conflict.
7. **Not taken as a key:** Command shortcuts pass through, and a held key's repeats are ignored.
8. **Source:** without a connected source pad chips are disabled and key chips work. Hits from other sources do not show and are not captured.
9. **Two windows:** a key set through one settings manager appears in a second one, and a change made there keeps both. A conflict whose other drum lost the key goes away.
10. **Reset:** the button changes nothing by itself. Cancel keeps the mappings. Reset restores all defaults and keeps the source.
11. **Listening to MIDI** starts and stops with the screen as before. The existing tests stay.
12. **VoiceOver:** each chip reads its drum, kind and value, and the clear button names what it clears.

### C. Hosted renders (macOS unit tests, PNGs written to `TOYBOX_ARTIFACT_DIR`)

Light and Dark each. The first size is the space above the dock, the second the board's window.

1. **1280 × 744 (832), Snare listening for a pad:** matches the update board.
2. **1280 × 744, states 1 to 3** of the states board: match it, without scrolling at rest.
3. **1024 × 452 (540), the default Mac window, and 390 × 756 (844):** match the states board.
4. **Without the Key column, 1180 × 732 (820) and 834 × 1106 (1194):** match the states board.
5. **Other sizes:** at 320 × 744, 640 × 320, 1024 × 300, 799 and 800pt nothing is wider than the window, no drum name is cut off, every control is at least 44 × 44pt, and a conflict strip is scrolled into view. Checked with Hi-Hat Pedal listening and in conflict, and with a long source name.
6. **Large text (iPad simulator, in `ToyboxTypeAccessibilityTests`):** at xxxLarge and the largest accessibility size nothing is wider than the window at 320, 390, 800 and 1180pt.

### D. Live

**macOS, UI test with `-UITesting -ResetState`:**

1. Settings opens on Input. Reset once, because `-ResetState` keeps settings.
2. Tap the Hi-Hat Pedal's key chip and press P: the chip shows P.
3. Tap the Hi-Hat's key chip and press F: the strip names Snare. Cancel: Hi-Hat keeps J. Do the same again, then Replace: Hi-Hat shows F, and Snare shows a plus.
4. Tap the Hi-Hat's key chip and press Escape: it keeps F. Tap it again and press the clear button: it shows a plus.
5. Visit Songs and return: the mappings are still there. "Reset all…" and Reset: all defaults are back.

**macOS, regular launch with a virtual MIDI source that the agent creates with a short CoreMIDI script.** The agent saves the app's settings before and restores them afterwards.

6. Choose the source, and send note 38: the bar shows it. `screenshot` in Light and Dark.
7. Set Cowbell to pad 60. Set it to 38: the strip names Snare. Replace moves it.
8. Start listening and send nothing: it stops after 10 seconds.
9. Remove the virtual source: the bar turns pink and the pad chips are dashed.
10. Set Ride to `;`, open Thunder Beat and press `;` while it plays: the press is registered.

**iPad simulator:** one `screenshot` of Input in portrait and one in landscape show no Key column and match the states board.

## Handoff

The implementation PR lists what differs from the ticket or board on purpose: no Key column on iPad, pads ask before they move, dashed pad chips without a source, reset keeps the source, the listening chip covering both places in tight rows, and Escape no longer being assignable.
