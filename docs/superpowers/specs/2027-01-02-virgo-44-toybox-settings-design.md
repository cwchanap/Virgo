# VIRGO-44 — Toybox Settings: list plus detail, Appearance and Drum notation

2027-01-02 · Proposed · [VIRGO-44](https://app.plane.so/cwchanap/browse/VIRGO-44/) (was HPA-1024) · Roadmap VIRGO-34 · [Implementation plan](../plans/2027-01-02-virgo-44-toybox-settings.md)

Baseline: main `bd1f1b7`. All blockers are merged: VIRGO-35, VIRGO-48 and VIRGO-49. This ticket blocks VIRGO-45 (input mapping).

Design source, all attached to the ticket:

- **Update board (2026-12-19):** Drum notation and Appearance at 1280 × 832, Light and Dark. It wins where boards differ.
- **States board (2027-01-02, `virgo-44-settings-states`):** drawn for this plan. The staff at rest with the app's real default positions, the reset confirm, Appearance with confetti, Input in the new frame, the default Mac window, iPad portrait and 390pt.
- **Earlier board (2026-12-12):** history only.

The boards decide layout, not where each drum sits.

## Goal and scope

Replace the Settings list and its pushed pages with one screen: three sections on the left, the selected one on the right.

In scope:

1. The section list (Input, Drum notation, Appearance) and the detail, with a back button at narrow width.
2. Appearance: three preview cards.
3. Drum notation: the restyled staff editor, the bar shown while a drum moves, reset with a confirm, and moving a drum with VoiceOver.
4. The drum picture component, which VIRGO-45 reuses.
5. Removing Audio settings and every "Soon" row.

Non-goals:

- Restyling Input. Its content keeps its current look and behaviour until VIRGO-45.
- New staff positions, or a change to how positions are stored or read by gameplay.
- Updating a chart that is already open when a position changes. It applies the next time a chart opens, as today.
- Remembering the selected section after gameplay or a restart.
- Moving drums with the arrow keys, security hardening and rare edge cases.

## Findings that shape the design

**1. Today's editor shows drums on the wrong lines.** It draws the staff two lines lower than the scale it places the notes on. The snare looks like it is on the top line, while gameplay draws it on the middle line. The kick looks like it is on the bottom line, while gameplay draws it two ledger lines below the staff. The new editor takes its positions from the same values as gameplay. Nothing stored changes, but every drum will appear lower on the staff than before.

**2. The editor reaches further than is useful.** Positions go up to five ledger lines above the staff and six below. The top ones are outside the editor today, and gameplay rows are only sized for the default positions. To show them all, the lines would be about half as far apart as on the board. See decision 1.

**3. Ten drums do not fit beside each other at narrow width.** In iPad portrait each would get about 40pt, and at 390pt about 30pt. See decision 2.

**4. Two iPad windows can overwrite each other.** Each window holds its own copy of all positions and saves the whole set, so moving a drum in one window undoes a change made in the other.

**5. The board puts the hi-hat in the space above the top line, which the app does not have.** Positions outside the staff are ledger lines only, apart from the space directly below it. The hi-hat's default is the top line. Adding the space would change what the setting stores, which the ticket rules out, so it stays a possible later ticket.

## Decisions that go past the ticket

**1. Drums can be moved up to three ledger lines above or below the staff.** That covers every default (one above, two below) and keeps the staff readable. A position saved further out still counts in gameplay. The editor shows that drum at its edge until it is moved.

**2. When there is no room for ten drums, the staff wraps onto two staves of five,** as sheet music does. Every drum stays visible with its name, at least 44pt wide, and without sideways scrolling.

**3. The bar sits under the staff as on the board, and takes the title row's place in low or narrow windows and with enlarged text.** There the staff needs the height, and a bar over the staff could cover the drum being moved.

**4. One set of confetti per screen.** The ticket puts it in a short detail panel, the board under the list. Appearance is the only short panel and shows it there. The other sections show it under the list. Windows without that room have none.

**5. The cowbell is a diamond, not the board's triangle,** because gameplay draws a diamond.

**6. "Kick Drum" becomes "Kick",** as on the boards. Only Settings uses this name.

## Architecture

| Unit | Responsibility |
|---|---|
| `SettingsView` | The screen: header, section list, detail, and the selected section. Uses `ToyboxListDetailFrame`, with its own back row at narrow width, as Scores does. |
| `SettingsSection` (new) | The three sections with title, icon, tile colour and identifier. |
| `SettingsLayout` (new) | Sizes for the space above the dock. Pure, like `ScoresLayout`. |
| `AppearanceSettingsView` | The three cards. Same stored setting as today. |
| `DrumNotationSettingsView` | Title, reset, staff, and the bar while a drum moves. |
| `DrumStaffEditor` (new) | Draws the staves and handles drag and VoiceOver. Gets positions and reports a move; knows nothing about storage. |
| `DrumStaffGeometry` (new) | Where each drum, line and ledger line goes, and which position a point belongs to. Pure and tested. Uses gameplay's position values. |
| `DrumNotationSettingsManager` | Moves out of the view file. Same key and format. Reloads when the setting changes elsewhere, which fixes finding 4. |
| `ToyboxDrumPicture` (new, shared) | A drum's picture at a given size, on a light tile in Dark. Decorative: the drum's name is always next to it. |
| `InputSettingsView` | Loses its own title, back row and ground. Keyboard and MIDI are stacked everywhere, as on iPad today, because two columns no longer fit beside the list. |
| `ToyboxAppShell`, `ContentView` | Settings gets the Toybox ground like the rest, so the shell's choice of ground goes. Settings no longer needs a navigation stack. |

`GameplayLayout.NotePosition` gets the names players see ("Third space"), replacing its current technical names. Its unused preview offsets go.

The confirm is the shared `.toyboxConfirmation`. The list rows, buttons and confetti are used as they are. Rows are the component's 68pt high, not the board's 64.

### Input inside the frame

Input listens to MIDI only while it is on screen and its destination is active. In the new frame "on screen" means selected beside the list, or opened at narrow width. Choosing another section, going back, leaving Settings or narrowing the window to the list stops listening and cancels a running key capture. The "Press any key" overlay covers the detail, not the scrolled content, so it is always visible.

## What the screen shows

### Sections

The wide layout opens on Input, the first row. The narrow layout opens on the list. The choice is kept while the player visits other destinations.

### Appearance

Light, Dark and System, each with a small drawing of the app in that look. System shows both halves. The selected card is filled with ink and has a check mark. Below: "Gameplay and results follow this too." Each card is one button for VoiceOver, with its selected state.

### Drum notation

| Part | Content |
|---|---|
| Title row | "Drum notation", "Drag a drum up or down.", and "Reset all…". At narrow width reset is a round icon button |
| Staff | One note head per drum in its drum colour, with the head shape gameplay uses, in the board's order. Ledger lines appear only at the drums that need them |
| Under the staff | Each drum's picture and name, which stay in place while its head moves |
| While moving | The head is larger with a hard shadow and snaps from position to position. Its name is emphasised, and the bar shows picture, name and target position |

Lines and spaces are counted from the bottom: "First line" to "Fifth line", "First space" to "Fourth space". Outside the staff: "First line above", "Space below", "First line below" and so on.

A move is saved when the drum is let go. If the system interrupts the drag, the drum goes back to where it was.

For VoiceOver each drum is one adjustable element, such as "Snare, Third line". Swiping up or down moves it one position and reads the new one.

Reset asks: "Reset drum notation?" "Every drum goes back to its default place on the staff." with Cancel and Reset.

## Layout

"Height" is the space above the dock.

- List and detail sit side by side from 800pt. The list takes a quarter of the width, between 240 and 320pt, which gives the board's 320pt at 1280. Below 800pt the list opens the detail.
- Beside the list, the detail is a card that fills the height. At narrow width its content sits on the ground.
- The staff has ten drums in one row from 560pt of its own width, and two staves of five below that.
- The distance between staff lines follows the height, from 14 to 30pt. In the default Mac window everything fits without scrolling. When it does not fit, the detail scrolls, and so do the sections in the list. A drag that starts on a drum moves the drum and never scrolls.
- Each drum's touch area is at least 44 × 44pt.
- The appearance cards are side by side from 390pt of their own width, and stacked below that.
- When the height is below 560pt, the header and paddings are the compact ones, as in Scores.
- Text grows with the system setting. Inside the staff it stops at the largest non-accessibility size, as on the Metronome screen, because names share a fixed width.

## Key trade-offs

- **Input looks out of place until VIRGO-45.** Old fonts and hairlines sit in a Toybox card. The ticket accepts this, and restyling it here would be thrown away.
- **Opening Settings on a wide window starts MIDI listening,** because Input is the first section. Listening there only fills the "last event" display.
- **The editor draws its own simple staff** instead of using the `DrumNotation` package. The package engraves rhythm in one ink colour and has no dragging. The editor shares only the position values and head shapes with gameplay, and a test holds the two together.
