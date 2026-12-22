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
- [ ] Check choosing a later part, with a small hand-written score that has a violin first, a piano second and a repeated section. Only piano notes come out, both passes are in order, and the repeat signs are drawn.
- [ ] Check timing on a copy: with D.C., D.S., fermatas and breath marks removed, the times are right and the drawing of the original is unchanged.
- [ ] Check the link to the drawing: every played note in `Reunion` and `morning-study` has a printed note with a frame, including notes on the other staff, notes under 8va and repeated bars.
- [ ] Check drawing: one system draws on a transparent background, recolours for Light and Dark with no dark pixel left in Dark, and can be drawn with one hand dimmed.
- [ ] Check layout: no title block, a number on every regular bar, both staves drawn when one is empty, the file's line breaks ignored, and rows that fill the width. A short first bar has no number, and the bar after it is number 1.
- [ ] Check the build: only the modules named in the spec are linked, and the audio module's macros do not stop an Xcode 26.1.1 build.
- [ ] Lay out and scroll the long Goldberg score in the trial app, on macOS and on the iPad simulator. Write down the layout time and the drawing time per system. They are the reference for acceptance check D.
- [ ] Post one comment on HPA-865 with pass or fail and the evidence for each check in the ticket. Say whether a file from the current MuseScore was tested.
- [ ] **Stop here if a check named in the ticket fails,** and update the spec for Verovio before going on. If only an extra check fails, such as the dimmed hand, keep the library and change that part of the spec first.

## Step 2 — Package and project setup

- [ ] Create `Packages/PianoScore` with the library pinned to the exact version, and add it to the app target. Give it the same `.gitignore` as `DrumNotation`.
- [ ] Raise the macOS minimum to 15 in the Xcode project, and update `CLAUDE.md` and `README.md`. The iPad minimum and `DrumNotation` stay as they are.
- [ ] Remove the macOS 15 version checks this makes pointless, in the drum sheet view and in two gameplay layout test files. Keep the iOS 18 part of those checks, because the iPad minimum is still 17.5.
- [ ] Commit both `Package.resolved` files: the Xcode workspace's and the new package's own, which `swift test` reads.
- [ ] Exclude `Packages/PianoScore/.build` in `.swiftlint.yml`. Without this, SwiftLint also checks the source of every downloaded dependency.
- [ ] In `ci.yml`, run the new package's tests, and extend the package coverage step and the upload that follows it from one package to both. Dependency sources stay out of the report. Add the new test folder to the ignore list in `codecov.yml`.
- [ ] Add `PackageBoundaryTests`, like the one in `DrumNotation`: it imports only `PianoScore` and uses every public entry point. Extend it as the API grows.
- [ ] **Check before going on:** the package tests, SwiftLint, and the macOS and iPad simulator builds all pass.

## Step 3 — Reader

- [ ] Add the test scores with a short README that gives each file's source and licence, and credits Marc Sabatella for `Reunion`. Derive the `.mscx`, `.xml` and `.mxl` variants from these files. A valid `.mxl` also needs a `META-INF/container.xml` that names the score.
- [ ] Load all five extensions, choose the part, and return the four error reasons.
- [ ] Tests: each extension loads, a damaged file and an unsupported file fail with their reason, a drums-only file and a score without notes are refused, and a one-staff part has no hands.
- [ ] Tests for choosing the part: an organ before a piano, an unmarked part before a piano, a file with only unmarked parts, and the violin and piano score from the trial with its repeats and endings.

## Step 4 — Playable score

- [ ] Build the notes, bars, beats, tempo changes and length by the rules in the spec, and the filter for both hands, right or left.
- [ ] Tests on the real scores: the counts and times in acceptance check A.
- [ ] Tests on small hand-written scores, one for each rule: ties, a key shared by two voices, a key shared by both hands (once for both, once for each hand), the same moment written as a triplet in one hand and not in the other, a two-staff score with one empty hand, a length that ends with the last bar, a note printed on the other staff, 8va, grace notes, first and second endings, a D.C. that is ignored, a fermata that adds no time, a short first bar, and 3/8 and 2/2.
- [ ] Test a grace note in the right hand on the same key and moment as an ordinary left-hand note, inside a repeat. Each pass gives one listed grace note, nothing to play for the right hand, and one note for the left hand and for both hands.
- [ ] Test tempo against times worked out by hand, not only by comparing the two formats, because both use the same conversion: 6/8 with a dotted quarter at 60 (two-second bars, beats a third of a second apart), and a score without a tempo mark (120).

## Step 5 — Sheet

- [ ] Lay out for a width as a pure call that returns an immutable sheet: frames for systems, staves, bars and notes in whole-sheet coordinates.
- [ ] Draw a finished sheet in the given ink, one canvas per system, with an optional dimmed hand. The view does no layout.
- [ ] General tests: every played note and bar has a frame on the sheet, frames lie inside the sheet, no row is wider than the given width, and staff frames sit inside their system.
- [ ] Tests on specific notes, as `DrumTabPlayheadAlignmentTests` does for drums. Lay out one loaded score at two widths, so that a known bar moves to another row. At each width, known notes resolve to the right bar, staff and height on the staff, with a drawn notehead inside the frame. Both passes of a repeat point to the same printed notes, and a shared key points to both noteheads. Include a row where one hand is empty.
- [ ] Drawing tests, on a transparent background because the Dark card is itself nearly black: in Dark, light ink is present and **no** pixel is close to the dark ink. A score with coloured marks passes the same test. With one hand dimmed, that staff is fainter and the other is unchanged.

## Step 6 — Developer preview and docs

- [ ] Add the debug preview with its two sample files, and set `DEVELOPMENT_ASSET_PATHS` for the app target to their folder. The project includes everything under `Virgo/` by default and does not have this setting yet.
- [ ] Add a hosted test that renders the preview in Light and Dark and writes PNGs when a screenshot folder is given, like the gameplay state gallery.
- [ ] Add a short `PianoScore` section to `CLAUDE.md`: what the package owns, the note rules, and that it is the only place that knows the library.

## E2E acceptance criteria (run by an agent)

Every check runs through XcodeBuildMCP, or `xcodebuild` and `swift test` if it is not available. macOS is the main platform. The iPad is used only where the ticket asks for it.

### A. Notes and times

Run the `PianoScore` package tests. They pass, and they assert:

| Score | Result |
|---|---|
| `morning-study.musicxml` | 141 judged notes, 57 right and 84 left. Bars 5 to 8 are played twice. The tempo goes from 92 to 72 at bar 7, both times, and back to 92 at the second bar 5. Second pass: bar 5 starts at 22.319 s and bar 7 at 27.536 s. Length 34.203 s. |
| `Reunion.mscz` and `Reunion.musicxml` | 343 judged notes each, 207 right and 136 left, and the same pitch, hand and start for every note in both files |
| Violin and piano score with a repeat | Piano notes only, both passes in order |
| 6/8 with a dotted quarter at 60 | Two-second bars, beats a third of a second apart |
| Small score with two endings | Bars play in the right order |
| Damaged file, drums-only file, score without notes | Each gives its reason and nothing crashes |

### B. Sheet matches the mockup

1. Run the hosted preview test with a screenshot folder set. It passes and writes the Light and Dark PNGs for both formats.
2. Open each `morning-study` PNG beside `piano-1-sheet.png` from the ticket and compare:
   - two staves joined by a brace, with clefs, key and time signature,
   - the tempo mark and the bar numbers,
   - dark ink on the light card, and light ink on the dark card,
   - rows that fill the width, with nothing cut off or overlapping.
3. The playhead, purple bar and "Perfect" label in the mockup are not expected. Small differences in spacing and in the number of bars per row are fine, because the library decides them.
4. The note list next to each sheet shows pitch, hand and time.

### C. Boundary and builds

1. A search for the library's module names in `Virgo`, `VirgoTests` and `VirgoUITests` finds nothing.
2. The macOS unit tests and both packages' tests pass.
3. The app builds for an iPad simulator.
4. A release archive for macOS does not contain the preview's sample files.

### D. Long score stays fast

1. A package test on the Goldberg score measures the layout time and the drawing time of each system, and prints both. It runs only when asked for, because CI machines are too uneven for time limits.
2. On the machine used for the trial, the layout time and the median drawing time per system are at most 1.5 times the trial's numbers, and the median drawing time stays under 8 ms, which is half a frame at 60 frames per second.
3. The live scrolling result on macOS and iPad comes from the trial and is part of its comment (check E). It is not repeated here.

### E. Trial result

Read HPA-865 through the Linear MCP. It has a comment with a result for every trial check in the ticket.

## Handoff

- The PR description links the trial comment and lists any test that already failed on main.
- Tell HPA-866 which formats passed and that there is a fourth reason for refusing a file, a score without notes. Tell HPA-869 how played IDs map to printed ones and that the dimmed hand is ready.
