# HPA-865 — Read MuseScore and MusicXML scores and draw the piano sheet

2026-12-22 · Proposed · [HPA-865](https://linear.app/cwchanap/issue/HPA-865/piano-read-musescore-and-musicxml-scores-and-draw-the-sheet) · [Implementation plan](../plans/2026-12-22-hpa-865-piano-score-package.md)

Baseline: main `8c76388`, which includes the Toybox refresh (HPA-1098) and the drum art (HPA-1097). Design source: the ticket image `piano-1-sheet.png` (Light and Dark). Later piano tickets that build on this one: HPA-866 (import), HPA-869 (follow a song), HPA-872 (judge and score).

## Goal and scope

Read a piano score from a MuseScore or MusicXML file, turn it into a list of notes the app can play and judge later, and draw it as a two-staff sheet in the app's Light and Dark colours. Players see nothing new yet. One PR.

In scope:

- A trial of the candidate library, with the result written on the ticket before anything is built on it.
- A new local package, `Packages/PianoScore`, that hides the library behind two things: a playable score and a showable sheet.
- The five file extensions `.mscz`, `.mscx`, `.musicxml`, `.xml` and `.mxl`.
- A developer preview in debug builds.
- The macOS minimum moves from 14 to 15 (see [Platform minimum](#platform-minimum)).

Non-goals:

- Importing files in the app, and any change to Songs, gameplay, scoring or SwiftData models.
- The playhead, highlighted bar and judgment label shown in the mockup. This ticket only supplies the positions they need. The sheet view can already dim one hand, but no screen uses that before HPA-869.
- D.C., D.S. and coda jumps, fingering, pedal, fermatas, note length, and drum parts from MusicXML.
- Hardening against hostile files, a layout cache, and any abstraction for swapping libraries at run time.
- Any change to `Packages/DrumNotation`.

## What is known about the library

The candidate is `swift-sheet-music` 4.55.0 (MIT). Its source was read for this spec. **It has not been compiled or run**, so everything below still has to be confirmed by the trial, including the expected note counts.

| Finding in the source | Effect on this design |
|---|---|
| All drawing code is marked macOS 15 or later, although its README says macOS 14. iOS 17 is fine. | Raise Virgo's macOS minimum to 15. |
| Its ready-made score view always draws black on white. | `PianoScore` has its own view, built on the library's public "draw one system" call, and recolours the result. |
| Under an 8va line, the stored pitch is the written one, not the sounding one. | `PianoScore` applies the octave shift. `Reunion` has an 8va line, so its test scores cover this. |
| Its repeat logic also follows D.C. and D.S. jumps, and its clock stretches time at fermatas and breath marks. | `PianoScore` neutralises these on a copy of the score before computing times. |
| Its audio module pulls in macro tooling. | Use only the loading, core, MIDI timing and drawing modules. |
| When it reads MusicXML, it keeps repeat signs only on the first part of the file. Endings and gradual tempo changes also sit on the top staff. | Choosing a later piano part must carry these over, or repeats are lost. |
| It gives a part without instrument information the default MIDI program 0, which is also the number for piano. | Program 0 is not evidence of a piano. |
| It hides empty staves if the file asks for it, and never numbers a short first bar. | Turn hiding off. Allow a bar without a number. |
| Its manifest still resolves about 11 packages, used or not. | Accept a slower first resolve in CI. Pin the exact version and commit the resolved file. |

## Architecture

```text
score file ─► PianoScore package ─┬─► PlayableScore   notes, bars, beats, tempo, length
              (only place that    │
               knows the library) └─► PianoSheet      drawing + where each note, bar and staff sits
                                          │
                       Virgo app ◄────────┘  passes in width and colours
```

`PianoScore` sits beside `DrumNotation`. Neither depends on the other. The app depends on both, and no library type appears in `PianoScore`'s public interface.

### Units inside the package

| Unit | Job | Depends on |
|---|---|---|
| Reader | Takes file data and name, checks the format, picks the piano part, returns a document or a clear error | Library loading and core |
| Playable score builder | Applies the note rules below and works out times | Library core and MIDI timing |
| Sheet layout | Lays the part out for a given width and returns an immutable sheet | Library layout |
| Sheet view | Draws a finished sheet. Holds no state | Library drawing, SwiftUI |

### Contract with the app

**Loading** gives one document with a title, a composer, the playable score and what is needed to lay out the sheet. It fails with one of four reasons: the format is not supported, the file cannot be read, the score has only drums, or the chosen part has no notes to play. The package returns reasons, not user-facing text. The wording belongs to HPA-866.

**Playable score** is an immutable, `Sendable` value:

| Part | Content |
|---|---|
| Notes, in time order | MIDI pitch as it sounds (`UInt8`, as in Virgo's MIDI input), start in seconds (`Double`, as in the metronome schedule), the set of hands it belongs to, whether it is judged, and its bar |
| Bars, in playing order | Printed bar number if it has one, start, length, time signature and beat times |
| Time signature | The package's own value with a beat count and a note value. Virgo's drum enum has only eight cases. |
| Tempo changes, in playing order | Time, speed in quarter notes per minute, and the marking as written (beat unit and number) for display. The first entry is always at time zero, with 120 when the file gives no tempo. When a repeat jumps back, the tempo that applies there is listed again. |
| Length | The end of the last played bar, not the last note |
| Staves | Whether the part has two staves. Callers never have to guess this from the notes. |

*One note per key and moment.* When both hands start the same key at the same played moment, the score holds **one** note that belongs to both hands. The package offers the judged notes for both hands, for the right or for the left, as a plain filter. So a shared key counts once when both hands play and once in each one-hand practice, and no later ticket has to merge notes. "The same moment" is decided in exact score time, before anything is turned into seconds. Only ordinary notes are merged. A grace note is always its own entry, is never judged, and keeps its own printed ID, even when the other hand plays the same key at that moment.

**Sheet** is an immutable, `Sendable` value, made by a pure layout call for a given width. All positions are in whole-sheet coordinates:

- the total size,
- one entry per system (row of music) with its frame and the frame of each staff in it,
- a frame for every printed bar and every printed note.

**Who does what.** The caller runs the layout off the main thread and swaps the finished sheet in one step, as the drum sheet does today. The view only draws the sheet it is given. This keeps the playhead and the bar highlight of HPA-869 in line with the drawing while a window is being resized.

**Identity.** A bar inside a repeat is printed once and played twice. So each played note and played bar has its own ID and also points at what is printed: one bar, and one or more notes when a key is shared. The app uses the played ID for judging and the printed ID to find the place on the sheet. This is what lets HPA-869 jump the playhead back at a repeat.

### Rules for notes

These are the ticket's decisions, and they all live in the playable score builder:

- The hand comes from the staff a note is **printed** on, also when it crosses over from the other staff.
- A tied note counts once, at its start.
- The same key starting twice at the same moment is one note, whether it comes from two voices or from both hands. It belongs to every hand it is printed for.
- Repeats are played out with first and second endings, at the tempo written in that bar. Jumps are ignored.
- Grace notes are listed but not judged. They take no time of their own, so a grace note before a note gets that note's start, and one after it gets that note's end. Ornaments and rolled chords count as their written notes at the written time.
- Beats follow the time signature's lower number, so 3/8 has three beats and 2/2 has two. Any grouping for the metronome is up to HPA-869.
- A tempo marking counts in its own beat unit. In 6/8, a dotted quarter at 60 is 90 quarter notes per minute, so the bar lasts two seconds and its six beats are a third of a second apart.
- A short first bar keeps its real length and has no number. The next bar is number 1.

### Choosing the part

The first match wins, in this order:

1. the first part the file identifies as a piano, by its instrument or its name,
2. the first part identified as another keyboard, such as an organ,
3. the first part that is not drums, because many MusicXML exports carry no instrument information.

Steps 2 and 3 are an addition to the ticket. If only drum parts exist, refuse the file.

Repeats, endings and tempo belong to the whole score, so they are kept when the other parts are dropped. The selection happens once, on a copy. The playable score and the sheet both come from that same copy, so their IDs match. The library's own "remove part" edit appears to move these marks correctly, and the trial tries it first.

### Drawing

- The app passes one ink colour as a plain value, and the package knows nothing about Toybox. Unlike the drum sheet, which has a second, lighter colour for staff lines, the piano mockup draws staff lines in ink too. Notes are not coloured by drum, level or hand. The card behind the sheet belongs to the app. Ink is `#17131F` in Light and `#F7F3FF` in Dark, and coloured marks in a file are drawn in ink too.
- One canvas per system in a lazy stack, so only visible rows are drawn. If the trial shows this is not smooth on the long score, try one cached image per system before giving up on the library.
- **One dimmed hand** is part of the view, because HPA-869 needs it and a single-colour drawing cannot add it later. The view draws a system in two passes, split halfway between the two staves, and gives the dimmed pass a lower opacity. Nothing is laid over the sheet, so a bar highlight behind it is not affected. A stem or beam that crosses between the staves changes strength at the split, which is acceptable.
- The title block is left out, regular bars are numbered, and the file's own line breaks are ignored so that rows fill the window. Both staves of a two-staff part are always drawn, also where one hand has nothing to play.

### Developer preview

A `#if DEBUG` view next to the Toybox gallery, reachable only from Xcode previews and hosted tests. It shows one MuseScore and one MusicXML score, each with its sheet and its list of notes with times. The two sample files live in a folder that the app target lists under Development Assets, a setting the project does not have yet. Xcode leaves such files out of archives, and an acceptance check proves it.

## Platform minimum

The ticket assumes the library draws on macOS 14. It does not. Two ways to deal with that:

| Option | Gain | Cost |
|---|---|---|
| **Raise Virgo to macOS 15 (chosen)** | No version checks in any of the four piano tickets | Virgo stops running on macOS 14 |
| Keep macOS 14 | Drum features still run on macOS 14 | Every piano screen needs a version check and a "needs macOS 15" state |

Confirmed by the project owner on 2026-12-22. There are no real users yet, so this is the cheaper option. The iPad minimum stays at 17.5.

## If the trial fails

A failed check means the package is built on Verovio instead, as the ticket says. The contract above stays the same, but MuseScore files are dropped, the sheet becomes a web view and an LGPL credit is needed. In that case, update this spec first, in the same PR, and say on HPA-866 that import is MusicXML only.

## Trade-offs

- **Own view instead of the library's view.** More code to own, but it is the only way to get Dark.
- **Applying note rules ourselves instead of reading the library's MIDI output.** MIDI output loses the staff a note is printed on and the link to the drawing, which are the two things later tickets need.
- **One note that knows its hands, instead of one note per hand.** Per-hand notes would need merging for both-hands play in every later ticket.
- **Reading the file again each time instead of storing notes.** Slower to open, but there is no second copy to keep in step. HPA-866 can add caching if opening is slow.
- **Relying on a young library written mostly by one person.** The package boundary and the exact pin keep the cost of leaving it inside one folder.

## Risks

These come from reading the library's source only. Each one is checked in the trial, before the package is built:

- **Timing without jumps and holds.** Removing D.C., D.S., fermata and breath stretching on a copy must not change the drawing. The library's score is a plain value, so this should hold.
- **Notes to drawing.** Every played note needs a frame on the sheet, including notes on the other staff, notes under 8va and repeated bars. This design walks the score itself and uses the library only to order the bars, because its MIDI events do not point back to printed notes.
- **Recolouring.** The library's "draw one system" call must leave the background transparent, with no black left in Dark, and splitting it in two for a dimmed hand must look right.
- **Repeats in a later part.** Taking the piano out of a file with several parts must keep the repeats, endings and tempo, in the times and in the drawing.
- **Layout options.** It must be possible to hide the title block, number every regular bar, always draw both staves and ignore the file's line breaks.
- **Unused modules.** The build must not fail on the macro tooling of the audio module that we do not use.

Other risks:

- No score saved by the current MuseScore is attached to the ticket. Unless one is added, the trial reports the newest file format as untested.
- The expected counts for `Reunion` were checked against MuseScore 3's own playback. If the library disagrees, find the rule that differs before changing a number.
