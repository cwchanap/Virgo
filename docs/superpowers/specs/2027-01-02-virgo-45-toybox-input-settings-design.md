# VIRGO-45 — Toybox Input settings: one row per drum

2027-01-02 · Proposed · [VIRGO-45](https://app.plane.so/cwchanap/browse/VIRGO-45/) (was HPA-1025) · Roadmap VIRGO-34 · [Implementation plan](../plans/2027-01-02-virgo-45-toybox-input-settings.md)

Baseline: main `17661b8`. The only blocker, VIRGO-44, is merged. This ticket blocks VIRGO-46 (removing the Engraved leftovers).

Design source, all attached to the ticket:

- **Update board (2026-12-19):** Input at 1280 × 832, Light and Dark. It wins where boards differ.
- **States board (2027-01-02, `virgo-45-input-states`):** drawn for this plan. Listening for a key, conflicts, a missing source, the reset confirm, the default Mac window, iPad and narrow windows.
- **Earlier board (2026-12-12):** history only. The states board redraws its narrow, conflict, unavailable and reset states in the newer style.

## Goal and scope

Replace the separate Keyboard and MIDI sections with one list. Each drum has one row, and its two chips are the controls.

In scope:

1. The MIDI source bar with the picker and the last hit.
2. One row per drum with a key chip and a pad chip: set, replace, clear.
3. Conflicts on the row, for keys and for pads.
4. "Reset all…" with the shared confirm.
5. Removing the full-screen "Press any key" overlay and the Learn, Replace and Clear buttons.

Non-goals:

- Several keys or pads per drum, velocity curves, profiles per device.
- Changing how gameplay reads keys or pads (except finding 1b), or how mappings are stored.
- Keyboard play on iPad.
- Picking a MIDI source automatically.
- Security hardening and rare edge cases.

## Findings that shape the design

**1. A key set in Settings can be dead in gameplay.** Settings and gameplay each have their own code that names a key, and they disagree. Setting a drum to `;` stores a name that gameplay never produces, so the drum stops reacting. The default for Ride works only because it was not set by hand. On layouts such as Dvorak more keys are affected. Both will use one function, the one gameplay has today, so gameplay itself does not change. A `;` that was set by hand before has to be set once more.

**1b. No mapped key gets through in gameplay on current macOS** (found while building). For each mapped key gameplay reads the event's `pressure`, and AppKit raises an exception for that on a key event, so the press is lost. Nothing uses the velocity of a key, so it is no longer read. Now that the press arrives, it is also used up, or macOS would beep at each one and Space would press the focused button. Holding a key is one hit, and shortcuts with Command, typed text and keys pressed in another window are none. This is the only change to gameplay input.

**2. Pads do not ask today either.** The ticket says keys should ask "the same as MIDI". In fact a pad that is already in use is moved silently too, and a text above the list says so afterwards. Both now ask first. The timeout and the check for a conflict stay, but a conflict no longer saves by itself.

**3. The iPad app cannot use a keyboard at all.** Key listening and keyboard play exist only on the Mac. On iPad the overlay opens today and never hears a key. See decision 1.

**4. Two windows can overwrite each other.** Each window keeps its own copy of all mappings and saves the whole set. VIRGO-44 fixed the same problem for drum positions.

**5. UI tests would change the player's own mappings.** Drum positions already have a separate store under `-UITesting`. Mappings do not.

## Decisions that go past the ticket

**1. iPad has no Key column.** The hint is "Tap a chip, then hit a pad.", and the unavailable bar does not mention keys. A chip that can never hear a key would be a dead control. Keyboard play on iPad would be a ticket of its own, and would bring the column back.

**2. Pad chips are dashed and disabled while there is no connected source.** Listening needs one, as today, and dashed means unavailable everywhere in Toybox. The source bar says what is missing. One thing is lost: without a connected source, a single pad can no longer be cleared. "Reset all…" still works.

**3. "Reset all…" keeps the chosen MIDI source.** Today it also forgets the source. The ticket and the confirm speak of mappings only, and forgetting the source would leave every pad chip disabled right after a reset.

**4. Where the wide listening chip does not fit beside the other chip, it covers both** until listening ends. That is the case in the default Mac window and in narrow ones.

**5. Key listening also ends when the window is no longer in front.** It has no timeout, and otherwise it would take a key typed in another window of the app.

**6. Escape cannot be assigned to a drum any more,** because the ticket makes it the way out.

## Architecture

| Unit | Responsibility |
|---|---|
| `InputSettingsView` | The screen in `SettingsPanel`: source bar, rows, reset. Starts and stops MIDI listening as today. |
| `InputMappingEditor` (new) | What is going on in the list: nothing, one chip listening, or one conflict. There is never more than one of these. Saves, clears and replaces through the settings manager. No SwiftUI, tested directly. Replaces `InputKeyCaptureState` and `InputKeyCaptureViewModel`. |
| `MIDILearnSession` | Keeps the timeout and the source check. When the pad belongs to another drum it reports that instead of saving. Its "Replaced …" message goes. |
| `InputMappingRow` (new) | One drum: picture, name, chips, and the conflict strip. Gets values and reports taps. |
| `MIDISourceBar` (new) | Picker and last hit. The only view that observes hits, so playing a kit does not redraw the list. |
| `KeyName` (new) | Names a key event for storage, shared by Settings and gameplay, and gives the text on the chip. |
| `InputSettingsManager` | Same keys and format. Picks up changes made in another window, and saves on top of what is stored, as `DrumNotationSettingsManager` does. |
| `SettingsLayout` | Whether the rows have one or two columns. |

`MappingSections` and `KeyCapturingOverlay` are deleted. `SettingsView` passes its store to Input, which gives UI tests their own mappings.

`SettingsPanel`, `ToyboxDrumPicture`, `.toyboxConfirmation` and the Toybox buttons are used as they are.

## What the screen shows

### MIDI source bar

| State | Picker | Beside it |
|---|---|---|
| Connected, with a hit | Name | Grape dot, pad icon, "38 · vel 96 · ch 10". The dot swells briefly on each hit |
| Connected, no hit yet | Name | "No MIDI activity yet" |
| Not connected | Warning icon and name, on a pink bar | "Not connected. Keys still work." |
| None chosen | "Choose a source" | "Needed to set pads." |
| None chosen, none found | "No MIDI device" | "Connect one to set pads." |

The menu lists the sources and "None". With a chosen source the bar shows only that source's hits. With none chosen it shows hits from any device, because gameplay accepts them too.

### Rows

Order as today: Kick, Snare, Hi-Hat, Hi-Hat Pedal, High Tom, Mid Tom, Low Tom, Crash, Ride, Cowbell. In two columns they run left to right, as on the board.

| Chip | Looks like | Tap |
|---|---|---|
| Mapped | "F", or pad icon and "38" | Listens |
| Empty | Plus | Listens |
| Listening | Sun, "Press a key…" or "Hit a pad…", with a clear button | Stops and keeps the mapping. The clear button stops and clears it |
| Unavailable pad | Dashed, number still readable | Nothing |

Key names on chips are short: "Space", ";", "←", "F5", a capital for a letter.

Listening ends without a change on:

- a tap on any chip. Another chip then starts listening
- Escape, for keys and for pads
- the existing 10 second timeout, for pads
- opening the reset confirm, choosing another source, or losing the source
- leaving Input, as today
- the window no longer being in front, for keys

Pressing the key a drum already has just ends listening. Shortcuts with Command are never taken as a key. A key that is held down counts only from its next press.

### Conflict

The row grows a pink strip: warning icon, "F is already used by Snare." or "Pad 38 is already used by Snare.", Replace and Cancel. Nothing is saved until Replace, which moves the mapping here and clears it on the other drum. Cancel, Escape, a tap on a chip, a reset or leaving Input keeps everything as it was. If the other drum gives up the key in another window, the strip goes away.

If the strip would be outside the visible part of the list, the list scrolls to it. Where the window is too low for all of the strip, it shows the end, with the two buttons.

### Reset

"Reset all mappings?" "Every key and pad goes back to its default." with Cancel and Reset. On iPad: "Every pad goes back to its default."

### VoiceOver

Each chip is one button, such as "Snare, key F" or "Snare, pad 38", with the hint to set a new one. Listening, a new mapping, a conflict and a timeout are announced. The clear button is its own element, "Clear key for Snare".

## Layout

- Two columns of rows from 620pt of content width, one column below. The default Mac window has two, iPad portrait has one.
- Chips share their width within a column, so Key and MIDI line up under their headings. Every chip and button is at least 44 × 44pt.
- The last hit sits beside the picker, and under it when there is no room.
- At 1280 × 832 and in iPad portrait everything fits without scrolling. In the default Mac window the list scrolls under the title row.
- Long drum names wrap onto a second line. A long source name is cut off in the bar and complete in the menu.
- Text in the rows and the bar grows up to xxxLarge, as in the staff editor.

## Key trade-offs

- **One editor for keys and pads** instead of two parallel states. It is what guarantees one listening chip and one conflict at a time.
- **The pad timeout stays in `MIDILearnSession`.** Moving it would rewrite tested code for no visible gain.
- **No extra explanation on a disabled pad chip.** The source bar above explains it for all ten.
