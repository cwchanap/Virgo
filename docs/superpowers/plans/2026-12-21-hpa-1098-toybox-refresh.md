# HPA-1098 — Toybox refresh: implementation plan

2026-12-21 · [Linear HPA-1098](https://linear.app/cwchanap/issue/HPA-1098/ui-toybox-refresh-level-colours-song-tints-dock-tiles-and-a-lighter) · [Design spec](../specs/2026-12-21-hpa-1098-toybox-refresh-design.md) · Base main `18ca37bc6134e4fc6a1ef049fbe2744219eeba58`

One PR on `jack65786656/hpa-1098-ui-toybox-refresh-level-colours-song`. The spec owns the design values. This file owns the order and the checks.

Hard constraints for every step:

- Do not edit anything under `Packages/DrumNotation/`, `VirgoTests/Goldens/` or `VirgoUITests/`.
- Do not change speed range, step, persistence, debounce, metronome scheduling, scoring or SwiftData models.
- Change callers and their tests in the same commit. Removed APIs get no shims.
- Run tests serially with `-parallel-testing-enabled NO`, and never run two `xcodebuild` jobs against one derived-data path.

Known issue: the full `VirgoTests` run has a pre-existing flaky SwiftData crash on main (`\Chart.difficulty` detached). Record the baseline in Step 0 so it is not mistaken for a regression.

## Step 0 — Baseline

- [ ] Run the macOS unit suite once on the untouched branch. Save the failing-test list (if any) for the PR description.
- [ ] Keep the mockup image and `toybox-lite-12-refresh.html` (Linear attachments on HPA-1098) in the session scratchpad for parity checks. Do not commit them.

## Step 1 — Theme roles

- [ ] `ToyboxCandy.swift`: add `Difficulty.toyboxCandy`, `DrumType.toyboxCandy` and `AppDestination.toyboxCandy` exactly as the spec table says. Every switch is exhaustive, with no `default`.
- [ ] `ToyboxTheme.swift`:
  - Add `paleTintOpacity` (0.16 / 0.22), `tintedCardOutline` (`0x17131F` / `0xA99FCF`) and `tick` (`0xB9B2C9` / `0x5B5178`) to `ToyboxThemeHex`.
  - Add `ToyboxThemeHex.paleTint(_:) -> UInt32`, which rounds per channel over `card`.
  - Mirror the new roles on `ToyboxTheme` and add `paleTint(_:) -> Color`.
- [ ] `ToyboxDesignSystemTests`:
  - The 12 pale-tint hex values from the spec.
  - The new hex roles.
  - All three candy maps.
  - Every Dark pale tint against `tintedCardOutline` reaches at least 3.0 : 1 (WCAG luminance computed in the test).
  - A guard that the old Dark `outline` would fail (< 3.0 : 1 for at least one tint). This documents why the role exists.

## Step 2 — Difficulty pads

- [ ] `ToyboxDifficultyPads`:
  - Remove `tint` from both initializers.
  - Fill pads with `difficulty.toyboxCandy.color`.
  - Iterate only present difficulties in `sortOrder`.
  - Delete `missingPad`.
- [ ] Update the gallery (`ToyboxSongPiecesGallerySection`) and `ToyboxSongPiecesTests`:
  - Drop the "Expert, unavailable" expectations.
  - `[.hard, .expert]` renders exactly 2 pad nodes.
  - Rasterize `[.easy, .medium, .hard, .expert]` in Light and Dark and sample each pad centre equal to its level candy (±2 per channel).
  - The 44 × 44 corner-press test still passes for a present pad.

## Step 3 — Dock tiles and tooltips

- [ ] `ToyboxMetrics`: replace `dockLabelHorizontalPadding` with `dockLabelLeadingPadding = 9` and `dockLabelTrailingPadding = 18`, and add `dockIconTileSize = 34`.
- [ ] `ToyboxDock.symbol(_:)`:
  - The glyph is at `dockIconSize` in `theme.textOnCandy`.
  - It is centred on a `dockIconTileSize` square with `chipRadius` corners, filled with `destination.toyboxCandy.color`.
  - The tile is used by both rows.
- [ ] Add `#if os(macOS) .help(destination.title) #endif` on each dock button.
- [ ] `ToyboxAppShellTests`:
  - Update the metrics test. The 320pt icon-row fit must still pass.
  - Add a hosted raster test in Light and Dark at 1280 wide (labelled) and 320 wide (icon-only). The pixel at each tile centre offset by 12pt toward the leading edge, clear of the glyph, equals the destination candy. This holds for the selected button too.
  - Dock buttons expose AXHelp equal to their title.
- [ ] `HostedAccessibilityProbe`: add `help: String?` to `HostedAccessibilityNodeInfo`, read with `performAXString(object, NSSelectorFromString("accessibilityHelp"))`.

## Step 4 — Round icon tooltip, drum ring tooltip, confetti

- [ ] `ToyboxRoundIconButton.body`: add `#if os(macOS) .help(accessibilityLabel) #endif`.
- [ ] `ToyboxDrumRing`: add the same on the preview `Button`, using `preview.accessibilityLabel`.
- [ ] `ToyboxActionsTests`: each gallery round icon button node has `help == label`.
- [ ] New `Virgo/components/Toybox/ToyboxConfetti.swift`, as the spec describes:
  - fixed shapes and positions
  - `.accessibilityHidden(true)` and `.allowsHitTesting(false)`
- [ ] Add a confetti tile to the foundations gallery, plus Light and Dark `#Preview`s.
- [ ] Test (in `ToyboxDisplayComponentsTests`): hosted confetti in a 400 × 240 frame exposes **no** accessibility labels. Its Light and Dark rasters each contain all six candy colours (±2) and the mode's `outline` colour.

## Step 5 — Speed readout text and slider ticks

- [ ] `PracticeSettingsService`:
  - Add `static roundedBPMText(_:)`, a verbatim move of `GameplayHeaderView.roundedTempoText`.
  - Add `static speedReadout(speed:baseBPM:)`.
  - Rename `speedPresets` to `speedTickMarks`.
  - Delete `formattedEffectiveBPM`.
- [ ] `PracticeSettingsServiceTests`:
  - Move the header `tempoText` cases and adapt them to the new wording: `(1.0, 140)` → `"100%"`, `(0.75, 140)` → `"75% · 105 BPM"`, `(1.25, 140)` → `"125% · 175 BPM"`, `(1.5, 140.4)` → `"150% · 211 BPM"`, `(0.75, 140.4)` → `"75% · 105 BPM"`.
  - NaN and ±infinity BPM return non-empty strings without trapping.
  - `roundedBPMText` keeps its existing cases.
  - Delete the `formattedEffectiveBPM` test and rename the presets test.
- [ ] `ToyboxSlider`: add `ticks: [Double] = []`, drawn behind the track at the knob-centre x for each value. Colour is `theme.ink` when within `step / 2` of `value`, else `theme.tick`.
- [ ] `ToyboxControlsTests`:
  - Rasterize a 230pt slider at value 1.0 with the four tick marks, in Light and Dark. The pixel 4pt above the track at the 1.0 tick x is `ink`, and at the 0.5 tick x it is `tick`.
  - The existing keyboard and VoiceOver step tests pass unchanged.
- [ ] Add a ticked slider to the controls gallery.

## Step 6 — Gameplay header

- [ ] `GameplayHeaderView`:
  - Delete `tempoChip`, `tempoText`, `roundedTempoText` and the `practiceSettings` property and init parameter.
  - `difficultyChip` uses `.candy(chart.difficulty.toyboxCandy)`.
  - `baseBPMText` uses `PracticeSettingsService.roundedBPMText`.
  - Remove the tempo chip slot from all three layouts. The compact layout's chip row keeps only the difficulty chip.
- [ ] Remove the argument at the `GameplayView.swift` header call site and in every test that builds a header: `GameplayHeaderViewTests`, `SwiftUIRenderingSettingsAndHeaderTests` and `ToyboxTypeAccessibilityTests`. Find them with `grep -rn "GameplayHeaderView(" VirgoTests Virgo`.
- [ ] `GameplayHeaderViewTests`:
  - Delete the tempo-text tests (moved in Step 5).
  - Change "header tempo chip reflects the slowed practice speed" into "header shows no tempo chip". At speed 0.75 the hosted labels contain the "<Difficulty> <level>" chip, and none of them contains "BPM at" or " · ".
  - The fractional and out-of-range BPM render test now asserts the ring label `"\(roundedBPMText(bpm)) BPM"`.
  - The 390pt header containment test still passes.

## Step 7 — Gameplay transport bar

- [ ] `GameplayControlsView`:
  - Delete the preset members and range labels listed in the spec.
  - `speedSection` = gauge icon + reserved-width readout + `ToyboxSlider(ticks: PracticeSettingsService.speedTickMarks, label: "Speed, 25 to 150 percent")`. The slider is 230pt wide in the regular and stacked bars; the compact bars keep 96pt.
  - Replace `clickToggle` with `clickButton`, as the spec describes. The slash is drawn only when off.
  - Each layout variant keeps its structure: `speedSection` and `clickButton` take the old speed, fine-speed and click slots.
- [ ] `GameplayControlsViewTests`:
  - Preset tests (71, 123) become readout tests. The node labelled "Speed" with identifier `gameplaySpeedValue` has value "100%" at 1.0 and "75% · 105 BPM" at 0.75 (sample track BPM 140; derive it from `DrumTrack.sampleData.first!.bpm` and do not hard-code it).
  - The slider label is "Speed, 25 to 150 percent" and its value text is "75%".
  - Click: the node labelled "Metronome click" has value "Off" and AXHelp "Metronome click". A press enables the metronome at `effectiveBPM`, and the re-render reads "On".
  - New test: the slider frame's minX is identical at speed 1.0 and 0.75, so the readout reserve holds.
  - Regular-width and 390pt containment tests use the new label sets.
- [ ] Delete `GameplayControlsPresetLayoutTests.swift`, including its pbxproj entry if the test target lists files explicitly. Check with `grep -n GameplayControlsPresetLayoutTests Virgo.xcodeproj/project.pbxproj`.
- [ ] Update the expected label and string lists in `ComponentRefactoringTests` (lines 183–200) and `GameplayViewTests` (line 586).
- [ ] `GameplayStateGalleryTests` still passes. Its PNGs now show the new bar and header.

## Step 8 — Guidance

- [ ] `CLAUDE.md` Toybox section:
  - The semantic role list gains level, drum and destination (as `toyboxCandy` extensions), `paleTint`, `tintedCardOutline` and `tick`.
  - Design rules: one colour per level, drum and destination; pads show only existing charts; icon-only buttons get a VoiceOver label plus a macOS `.help` tooltip; `Difficulty.color` is legacy and must not be extended.
  - Shared paths list `ToyboxConfetti`.
  - The gameplay line notes: no tempo chip, a ticked slider and no presets, the speed readout via `PracticeSettingsService.speedReadout`, and the round metronome click button.
- [ ] Do not touch the Engraved / Ink guidance (HPA-1070 owns that).

## Verification commands

```sh
swiftlint lint
xcodebuild test -project Virgo.xcodeproj -scheme Virgo -destination 'platform=macOS' -configuration Debug \
  -only-testing:VirgoTests -parallel-testing-enabled NO ONLY_ACTIVE_ARCH=NO CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO -derivedDataPath ./DerivedData
xcodebuild test -project Virgo.xcodeproj -scheme Virgo -destination 'platform=macOS' \
  -only-testing:VirgoUITests -parallel-testing-enabled NO -derivedDataPath ./DerivedData
swift test --package-path Packages/DrumNotation
git diff --exit-code main -- VirgoTests/Goldens Packages/DrumNotation VirgoUITests
git diff --check
```

## E2E acceptance criteria (agent-executed)

The change is shared SwiftUI. The only platform-specific code is the macOS tooltip.

- Live visual parity runs on **one platform**, an iPad simulator, through **XcodeBuildMCP**.
- Tooltips are macOS-only, so the macOS hosted AXHelp tests in gate A2 are their acceptance check.
- XcodeBuildMCP's macOS workflow is not enabled here, so the macOS suites run through the `xcodebuild` fallback that `CLAUDE.md` documents.
- The agent judges each screenshot against the mockup board with the listed criteria. No check is done by a human.

### A. Automated gates (all must pass)

1. `swiftlint lint` reports no new errors.
2. `VirgoTests` on macOS is green, apart from the Step 0 baseline flakes. This includes:
   - the new theme, pad, dock, tooltip, confetti, tick, readout and click tests
   - `GameplayHeaderViewTests` and `GameplayStateGalleryTests`
   - `DrumTabGoldenTests` and `DrumTabPlayheadAlignmentTests`
3. `VirgoUITests` on macOS is green, unchanged.
4. `git diff --exit-code main -- VirgoTests/Goldens Packages/DrumNotation VirgoUITests` exits 0. Goldens, the package and the UI tests are untouched.
5. The iPad simulator build succeeds: XcodeBuildMCP `build_sim`.

### B. Dock, Light and Dark (XcodeBuildMCP, iPad simulator)

1. `session_show_defaults`. If anything is unset, call `session_set_defaults` with:
   - `projectPath: Virgo.xcodeproj`
   - `scheme: Virgo`
   - an installed **iPad** simulator (for example `iPad Pro 11-inch (M4)`; never an iPhone)
2. `build_run_sim` with `launchArgs: ["-UITesting", "-ResetState", "-appearanceMode", "light"]`. Tap through the start screen to the shell.
3. `snapshot_ui` shows the `dockCard` with `dock.songs`, `dock.metronome`, `dock.scores` and `dock.settings`, each labelled by its title.
4. `screenshot`, compared to the dock on the **Songs grid · Light** board:
   - Each destination icon sits on a rounded square tile: Songs tomato, Metronome sky, Scores sun, Settings grape.
   - Glyphs on the tiles are dark ink.
   - Labels sit beside the tiles.
   - The selected destination is an ink pill with white text and its tile still coloured.
5. `tap` `dock.metronome`, then `screenshot`. The ink pill moves to Metronome and every tile keeps its colour.
6. `stop_app_sim`, then `launch_app_sim` with `"-appearanceMode", "dark"`. Repeat 3–5 against **Songs grid · Dark**:
   - The dock card is `#2C2542` with a `#7D72A3` outline.
   - The selected pill is light (`#F7F3FF`) with dark text.
   - Tiles have the same candy colours as Light.

### C. Gameplay, Light (XcodeBuildMCP, iPad simulator)

1. Relaunch with `"-appearanceMode", "light"`. Navigate with `snapshot_ui` + `tap` / `type_text`: Start → Songs → search "Thunder Beat" → expand the row → pick the **Medium** chart, or the first chart the row offers.
2. `snapshot_ui` must show:
   - `gameplayRoot`, `gameplayBackButton` and the "<Difficulty> <level>" chip.
   - `gameplaySpeedValue` labelled "Speed" with value "100%".
   - The slider labelled "Speed, 25 to 150 percent".
   - `gameplayClickButton` labelled "Metronome click".
   - It must **not** contain "Speed presets", "Click on", "Click off", any label containing "BPM at", or standalone "25" / "150" texts.
3. `screenshot`, compared to the **Gameplay · Light** board:
   - The difficulty chip fill is the level colour (Medium sky `#6BB2FF`; Easy mint, Hard sun, Expert tomato), with dark text.
   - There is no tempo chip.
   - The drum ring shows the chart BPM.
   - Transport bar, left to right: restart, ink play, skip, elapsed time, grape progress bar, total time, gauge icon, "100%", slider, round metronome button.
   - The slider shows four vertical ticks taller than the track, with the tick under the knob in ink and the others grey.
   - The metronome button is a white circle with a slashed metronome glyph (click off at launch).
4. Drag the slider knob left with `swipe` (or `tap` it, then `key_press` left arrow five times) to reach 75%. `snapshot_ui`: `gameplaySpeedValue` value reads "75% · <round(0.75 × bpm)> BPM". `screenshot`:
   - the readout shows the same text
   - the slider's left edge has not moved compared with step 3
   - the 75 tick is now ink
5. Take the slider back to 100% the same way. The value reads "100%", with no "BPM" suffix.
6. `tap` `gameplayClickButton`. `snapshot_ui`: value "On". `screenshot`: an ink-filled circle with a white metronome glyph and no slash, as on the board. `tap` again and the value is back to "Off".

### D. Gameplay, Dark

1. Relaunch with `"-appearanceMode", "dark"` and repeat C1–C6 against **Gameplay · Dark**:
   - The level chip keeps its candy colour.
   - Inactive ticks are `#5B5178` and the active tick is light (`#F7F3FF`).
   - The click button when on is a light fill with a dark glyph.
   - The slider track is outlined in `#7D72A3`.

### E. Pieces with no live screen yet (hosted screenshots)

Difficulty pads, pale song tints, the tinted-card outline and confetti are not mounted on any built screen yet. Their parity is checked from the gallery PNGs.

1. Run `xcodebuild test … -only-testing:VirgoTests/ToyboxSongPiecesTests -only-testing:VirgoTests/ToyboxDesignSystemTests -only-testing:VirgoTests/ToyboxControlsTests` with `TEST_RUNNER_TOYBOX_ARTIFACT_DIR=<scratchpad>/toybox`. All pass.
2. Open `song-pieces-light.png` and `song-pieces-dark.png`. Compare the pads with the Songs grid boards:
   - flat rounded squares with no outline
   - E mint, M sky, H sun, EX tomato
   - dark letters
   - only present charts shown, with no dashed pad
3. Open `toybox-foundations-light.png` and `toybox-foundations-dark.png`:
   - The six pale tint swatches match the board card fills listed in the spec.
   - The Dark tinted swatches carry the lighter `#A99FCF` outline, visibly brighter than the plain `#7D72A3` card outline next to them.
   - Level, drum and destination swatch rows match the spec tables.
   - The confetti tile shows six outlined candy shapes.
4. Open `controls-light.png` and `controls-dark.png`. The ticked slider matches the gameplay board's slider.

## Handoff

- The PR description lists any Step 0 baseline flakes.
- It records the deliberate deviations:
  - Dark tinted-card outline `#A99FCF` instead of the board's `#7D72A3`, to meet 3:1.
  - A reserved readout width, so there is a gap after "100%".
  - A slash drawn in code, because there is no `metronome.slash` symbol.
  - SF Symbols instead of the board's SVG glyphs.
