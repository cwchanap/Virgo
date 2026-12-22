# HPA-865 — Piano score package: implementation plan

2026-12-22 · [Linear HPA-865](https://linear.app/cwchanap/issue/HPA-865/piano-read-musescore-and-musicxml-scores-and-draw-the-sheet) · [Design spec](../specs/2026-12-22-hpa-865-piano-score-package-design.md) · Base main `8c76388`

One implementation PR. The spec owns the decisions. This plan owns the order and the checks. It needs a Mac with Xcode 26.1.1 or the same Swift version as CI.

Hard constraints for every step:

- Only `Packages/PianoScore` may import the library.
- No edits to `Packages/DrumNotation`, `VirgoTests/Goldens`, SwiftData models or Songs. The only gameplay edit is the version-check cleanup in Step 2.
- Only files the ticket marks as free to share may be committed: `morning-study`, `Reunion` and `open-goldberg-variations`. Do not copy the library's own test files, which are GPL.
- Run tests serially, and never run two `xcodebuild` jobs against one derived-data path.

## Step 1 — Trial (gate)

- [ ] In a throwaway project outside the repo, build the library at exactly 4.55.0 for macOS and for an iPad simulator.
- [ ] Load all four test scores. For each, print the note count per hand, the bars with time signatures, the tempo marks, and the repeats and endings.
- [ ] Compare `morning-study` and both `Reunion` files with the counts in acceptance check A.
- [ ] Draw a score in Light and Dark with the approach in the spec, and get a frame for a note, a bar and a staff.
- [ ] Scroll the long Goldberg score on macOS and on the iPad simulator, and record both (acceptance check D).
- [ ] Post one comment on HPA-865 with pass or fail and the evidence for each check in the ticket. Say whether a file from the current MuseScore was tested.
- [ ] **Stop here if a check fails.** Update the spec for Verovio before going on.

## Step 2 — Package and project setup

- [ ] Create `Packages/PianoScore` with the library pinned to the exact version, and add it to the app target.
- [ ] Raise the macOS minimum to 15 in the Xcode project, and update `CLAUDE.md` and `README.md`. The iPad minimum and `DrumNotation` stay as they are.
- [ ] Remove the macOS 15 version checks this makes pointless, in the drum sheet view and in two gameplay layout test files. Keep the iOS 18 part of those checks, because the iPad minimum is still 17.5.
- [ ] Commit the updated `Package.resolved`.
- [ ] Add the package's tests and coverage to CI beside the `DrumNotation` ones, and its test folder to the coverage ignore list.

## Step 3 — Reader

- [ ] Add the test scores with a short README that gives each file's source and licence, and credits Marc Sabatella for `Reunion`. Derive the `.mscx`, `.xml` and `.mxl` variants from these files.
- [ ] Load all five extensions, choose the part, and return the three error reasons.
- [ ] Tests: each extension loads, a damaged file and an unsupported file fail with their reason, a drums-only file is refused, a file with several instruments uses its piano, and a one-staff part has no hands.

## Step 4 — Playable score

- [ ] Build the notes, bars, beats, tempo changes and length by the rules in the spec.
- [ ] Tests on the real scores: the counts and times in acceptance check A.
- [ ] Tests on small hand-written scores, one for each rule: ties, a key shared by two voices, a key shared by both hands, a note printed on the other staff, 8va, grace notes, first and second endings, a D.C. that is ignored, a fermata that adds no time, a short first bar, and 3/8 and 2/2.

## Step 5 — Sheet

- [ ] Lay out for a width and expose the frames of notes, bars and staves by printed ID.
- [ ] Draw one canvas per system in the given ink colour.
- [ ] Tests: every played note and bar has a frame on the sheet, frames lie inside the sheet, no row is wider than the given width, and a rendered system contains the requested ink in Light and in Dark.

## Step 6 — Developer preview and docs

- [ ] Add the debug preview with its two sample files in a development-assets folder.
- [ ] Add a hosted test that renders the preview in Light and Dark and writes PNGs when a screenshot folder is given, like the gameplay state gallery.
- [ ] Add a short `PianoScore` section to `CLAUDE.md`: what the package owns, the note rules, and that it is the only place that knows the library.

## E2E acceptance criteria (run by an agent)

Every check runs through XcodeBuildMCP, or `xcodebuild` and `swift test` if it is not available. macOS is the main platform. The iPad is used only where the ticket asks for it.

### A. Notes and times

Run the `PianoScore` package tests. They pass, and they assert:

| Score | Result |
|---|---|
| `morning-study.musicxml` | 141 judged notes, 57 right and 84 left. Bars 5 to 8 are played twice. The tempo goes from 92 to 72 at bar 7, both times. |
| `Reunion.mscz` and `Reunion.musicxml` | 343 judged notes each, 207 right and 136 left, and the same pitch, hand and start for every note in both files |
| Small score with two endings | Bars play in the right order |
| Damaged file, drums-only file | Each gives its reason and nothing crashes |

### B. Sheet matches the mockup

1. Run the hosted preview test with a screenshot folder set. It passes and writes the Light and Dark PNGs for both formats.
2. Open each `morning-study` PNG beside `piano-1-sheet.png` from the ticket and compare:
   - two staves joined by a brace, with clefs, key and time signature,
   - the tempo mark and the bar numbers,
   - dark ink on the light card, and light ink on the dark card, with no black marks left in Dark,
   - rows that fill the width, with nothing cut off or overlapping.
3. The playhead, purple bar and "Perfect" label in the mockup are not expected. Small differences in spacing and in the number of bars per row are fine, because the library decides them.
4. The note list next to each sheet shows pitch, hand and time.

### C. Boundary and builds

1. A search for the library's module names in `Virgo`, `VirgoTests` and `VirgoUITests` finds nothing.
2. The macOS unit tests and both packages' tests pass.
3. The app builds for an iPad simulator.
4. A release archive for macOS does not contain the preview's sample files.

### D. Long score scrolls smoothly

Part of the trial. Repeat it with the finished `PianoScore` view, using a temporary screen that is not committed.

1. Show the Goldberg score on macOS and on an iPad simulator, scroll from top to bottom at a steady speed, and record at 30 frames per second.
2. Extract the frames. While the sheet is moving, no freeze lasts longer than about 100 ms (three identical frames in a row).
3. Resize the macOS window during the test. The old sheet stays visible until the new one appears.

### E. Trial result

Read HPA-865 through the Linear MCP. It has a comment with a result for every trial check in the ticket.

## Handoff

- The PR description links the trial comment and lists any test that already failed on main.
- Tell HPA-866 which formats passed, and tell HPA-869 how played IDs map to printed ones.
