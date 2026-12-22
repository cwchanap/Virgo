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
- [ ] `ToyboxCard`: replace `fill: Color?` with `tint: ToyboxCandy? = nil`. A tint resolves `theme.paleTint(tint)` as the fill and `theme.tintedCardOutline` as the outline colour, **also when dashed**. `isDashed` only selects the dash pattern and `dashedOutlineWidth`; `unavailableOutline` is the colour only for an untinted dashed card. No caller passes `fill:` today; confirm with `grep -rn "ToyboxCard(" Virgo VirgoTests`.
- [ ] New `Virgo/components/Toybox/Previews/ToyboxColorRolesGallerySection.swift`:
  - level, drum and destination swatch rows
  - the six pale tints as `ToyboxCard(tint:)` samples next to one plain card
  - listed in `ToyboxGallery`

  Do **not** grow `ToyboxFoundationsGallerySection`. It is at 273 lines, near the 300-line type-body limit, and its test uses a fixed 1280 × 1840 canvas.
- [ ] `ToyboxDesignSystemTests`:
  - The 12 pale-tint hex values from the spec.
  - The new hex roles.
  - All three candy maps.
  - Every Dark pale tint against `tintedCardOutline` reaches at least 3.0 : 1 (WCAG luminance computed in the test).
  - A guard that the old Dark `outline` would fail (< 3.0 : 1 for at least one tint). This documents why the role exists.
  - `ToyboxCard(tint: .sun)` in Dark: the raster samples outline `#A99FCF` and fill `5A4B41` (±2).
  - `ToyboxCard(tint: .sun, isDashed: true)` in Dark: a painted dash on the top edge samples `#A99FCF`, not `#7D72A3`. Scan the top-edge row for the first non-ground pixel rather than hard-coding a dash phase.
  - The colour-roles section rasterizes in Light and Dark to `toybox-roles-{light,dark}.png` under `TOYBOX_ARTIFACT_DIR`. It gets its own canvas size, sized to fit, with the same ground-only border and minimum-ink checks as the foundations gallery.

## Step 2 — Difficulty pads

- [ ] `ToyboxDifficultyPads`:
  - Remove `tint` from both initializers.
  - Fill pads with `difficulty.toyboxCandy.color`.
  - Iterate only present difficulties in `sortOrder`.
  - Delete `missingPad`.
- [ ] Update the gallery (`ToyboxSongPiecesGallerySection`) and `ToyboxSongPiecesTests`:
  - Drop the "Expert, unavailable" expectations.
  - Two-button check: the **dictionary** initializer with `[.hard: 8, .expert: 9]` and a non-nil `onSelect` renders exactly 2 pad buttons. The set initializer collapses into one summary element, so assert separately that `available: [.hard, .expert]` exposes the single label "Charts: Hard, Expert".
  - Rasterize `[.easy, .medium, .hard, .expert]` in Light and Dark. For each pad, average a 3 × 3pt patch about 13pt above the pad's centre, clear of the letter (whose crossbar sits at the centre) and the 11pt corner arcs. It must equal the level candy (±2 per channel).
  - The 44 × 44 corner-press test still passes for a present pad.

## Step 3 — Dock tiles and tooltips

- [ ] `ToyboxMetrics`: replace `dockLabelHorizontalPadding` with `dockLabelLeadingPadding = 9` and `dockLabelTrailingPadding = 18`, and add `dockIconTileSize = 34`.
- [ ] `ToyboxDock.symbol(_:)`:
  - The glyph is at `dockIconSize` in `theme.textOnCandy`.
  - It is centred on a `dockIconTileSize` square with `chipRadius` corners, filled with `destination.toyboxCandy.color`.
  - The tile is used by both rows.
- [ ] `ToyboxDock`: keep the tile's default 9pt vertical breathing room `(dockButtonHeight − dockIconTileSize) / 2` in both rows inside the 52pt min frame so the selection pill stays visible when Dynamic Type scales the tile; default icon-row metrics stay 64 × 52 / 284pt row.
- [ ] Add `#if os(macOS) .help(destination.title) #endif` on each dock button.
- [ ] `ToyboxAppShellTests`:
  - Update the metrics test. The 320pt icon-row fit must still pass.
  - Add a hosted raster test in Light and Dark at 1280 wide (labelled) and 320 wide (icon-only). Sample 14pt toward the leading edge from each tile centre: 3pt inside the 34pt tile's edge, vertically centred, clear of the 21pt glyph's antialiasing and the 11pt corner arc. The pixel equals the destination candy (±2). This holds for the selected button too.
  - Dock buttons expose AXHelp equal to their title.
- [ ] `HostedAccessibilityProbe`: add `help: String?` to both `HostedAccessibilityNodeInfo` and `HostedAccessibilityElementFrameInfo`, read with `performAXString(object, NSSelectorFromString("accessibilityHelp"))`. The frame walk returns every element, which the tooltip tests need, because galleries repeat labels.

## Step 4 — Round icon tooltip, drum ring tooltip, confetti

- [ ] `ToyboxRoundIconButton` → `ToyboxRoundIconButton<Icon: View>`:
  - Store `icon: Icon` and add `init(accessibilityLabel:diameter:prominent:previewPressed:action:icon:)` with `@ViewBuilder icon`.
  - Keep `init(systemImage:…) where Icon == Image`, so no existing caller changes.
  - The body adds `#if os(macOS) .help(accessibilityLabel) #endif`.
- [ ] `ToyboxDrumRing`: add the same `.help` on the preview `Button`, using `preview.accessibilityLabel`.
- [ ] `ToyboxActionsTests`:
  - Use `hostedAccessibilityFramesAndWindow` and assert **every** element whose label is a round icon label in the gallery ("Restart" ×3, "Pause" ×2, …) has `help == label`. The first-match node probe would miss duplicates.
  - Add a custom-icon `ToyboxRoundIconButton` to the actions gallery, and assert it exposes its label and help.
- [ ] `ToyboxSongPiecesTests`: the drum ring preview button exposes `help == label`.
- [ ] New `Virgo/components/Toybox/ToyboxConfetti.swift`, as the spec describes:
  - fixed shapes and positions
  - `.accessibilityHidden(true)` and `.allowsHitTesting(false)`
  - fixed point sizes (28 to 44pt); unit-space centres inside `0.08...0.92`
- [ ] Add a confetti tile to `ToyboxDisplayGallerySection`, next to the stickers, plus Light and Dark `#Preview`s. If the display gallery's border check fails, grow `ToyboxDisplayComponentsTests.gallerySize` (1280 × 1200) to fit.
- [ ] Test (in `ToyboxDisplayComponentsTests`): hosted confetti in a 400 × 240 frame exposes **no** accessibility labels. Its Light and Dark rasters each contain all six candy colours (±2) and the mode's `outline` colour.

## Step 5 — Speed readout text and slider ticks

Every sub-step leaves the app and test targets building. Each moved API switches all of its callers in the same step, with no shims. The `speedPresets` rename waits for Step 7, where its last consumer is removed.

- [ ] `PracticeSettingsService`:
  - Move `GameplayViewModel.isFullSpeed` here as `nonisolated static isFullSpeed(_:)`, body unchanged. Switch its callers in `GameplayViewModel+Playback.swift` (lines 109, 312) and `+SpeedControl.swift` (line 110), and `GameplayViewModelSpeedTests.testIsFullSpeedTolerance`. Scoring does not change.
  - Move `GameplayHeaderView.roundedTempoText` here as `nonisolated static roundedBPMText(_:)`, verbatim. Switch the header's own calls (`tempoText` body and `baseBPMText`) and `GameplayHeaderViewTests` line 66 in this step.
  - Add `nonisolated static speedReadout(speed:baseBPM:)`. `isFullSpeed(speed)` → `"100%"`. Otherwise `"\(percent)% · \(roundedBPMText(baseBPM * speed)) BPM"`, where `percent` is `roundedBPMText(speed * 100)`. If that reads `"100"`, `percent` is `String(format: "%.2f", locale: POSIX, speed * 100)` with trailing zeros and dot trimmed. Never use `Int(...)` on unvalidated input.
  - Delete `formattedEffectiveBPM`.
- [ ] `PracticeSettingsServiceTests`:
  - Move the header `tempoText` cases and adapt them to the new wording: `(1.0, 140)` → `"100%"`, `(0.75, 140)` → `"75% · 105 BPM"`, `(1.25, 140)` → `"125% · 175 BPM"`, `(1.5, 140.4)` → `"150% · 211 BPM"`, `(0.75, 140.4)` → `"75% · 105 BPM"`.
  - NaN and ±infinity BPM return non-empty strings without trapping.
  - NaN and ±infinity **speed** return non-empty strings without trapping.
  - `(0.996, 140)` → `"99.6% · 139 BPM"` (not full speed, so the played tempo shows).
  - `(1.00005, 140)` → `"100%"` (the existing `isFullSpeed` drift case).
  - `(0.99989, 140)` → `"99.99% · 140 BPM"`. `(0.9999, 140)` stays `"100%"` because `isFullSpeed` is unchanged (matches the shipped tests).
  - `roundedBPMText` keeps its existing cases.
  - Delete the `formattedEffectiveBPM` test. The presets test is renamed in Step 7.
- [ ] `ToyboxSliderMath` (painting helpers only; `adjusted` and the drag, keyboard and VoiceOver maths stay untouched):
  - `visibleTicks(_:in:)`: finite, inside `range` and deduplicated in first-seen order, since the values are `ForEach` IDs.
  - `isActiveTick(_:value:in:step:)`: `half` is half of the finite `step > 0`, else half of a tenth of the range. Returns false when `tick`, `value` or `half` is non-finite, otherwise `((tick - half)...(tick + half)).contains(value)`. Use a closed interval, not `abs(tick - value) <= half`: `abs(0.775 - 0.75)` is `0.025000000000000022`.
- [ ] `ToyboxSlider`: add `ticks: [Double] = []`. Draw `visibleTicks` as 3 × 34pt capsules behind the track at the knob-centre x for each value. Colour is `theme.ink` when `isActiveTick`, else `theme.tick`.
- [ ] `ToyboxControlsTests`:
  - Pure tests:
    - `visibleTicks` drops NaN, ±infinity, out-of-range and duplicate ticks.
    - `isActiveTick` for the 0.75 tick at step 0.05 is true at 0.725 and 0.775 (both closed ends) and false at 0.72 and 0.78.
    - `isActiveTick` with `step: nil` uses a tenth of the range; non-finite inputs and an overflowing implicit width return false.
  - Raster: render the slider at value 1.0 with the four tick marks on a 230 × 44pt canvas with `rasterizeView` at scale 1, in Light and Dark. Sample row 6, inside the tick tip (5–7pt), above the knob's top at 7pt and the track at 13pt. Use each tick's centre column, from the knob-centre maths. Expect `ink` at the 1.0 tick and `tick` at the 0.5 tick (±2).
  - The existing keyboard and VoiceOver step tests pass unchanged.
- [ ] Add a ticked slider to the controls gallery.

## Step 6 — Gameplay header

- [ ] `GameplayHeaderView`:
  - Delete `tempoChip`, `tempoText`, `roundedTempoText` and the `practiceSettings` property and init parameter.
  - `difficultyChip` uses `.candy(chart.difficulty.toyboxCandy)`.
  - `baseBPMText` uses `PracticeSettingsService.roundedBPMText`.
  - Remove the tempo chip slot from all three layouts. The compact layout's chip row keeps only the difficulty chip.
- [ ] Remove the argument at the `GameplayView.swift` header call site, in the header's own `#Preview` (lines 255–261), and in every test that builds a header: `GameplayHeaderViewTests`, `SwiftUIRenderingSettingsAndHeaderTests` and `ToyboxTypeAccessibilityTests`. Find them with `grep -rn "GameplayHeaderView(" VirgoTests Virgo`.
- [ ] `ToyboxFeedbackGallerySection` chips (lines 29–31): "Medium 50" uses `.candy(Difficulty.medium.toyboxCandy)` instead of grape. The `"105 BPM at 75%"` chip becomes `PracticeSettingsService.speedReadout(speed: 0.75, baseBPM: 140)`, so the gallery matches gameplay.
- [ ] `GameplayHeaderViewTests`:
  - Delete the tempo-text tests (moved in Step 5).
  - Change "header tempo chip reflects the slowed practice speed" into "header shows no tempo chip". At speed 0.75 the hosted labels contain the "<Difficulty> <level>" chip, and none of them contains "BPM at" or " · ".
  - The fractional and out-of-range BPM render test now asserts the ring label `"\(roundedBPMText(bpm)) BPM"`.
  - Line 111: drop `"160 BPM"` from the **rendered-text** list. `ToyboxDrumRing` paints bare `"160"`, and "160 BPM" was only the tempo chip's text.
- [ ] `SwiftUIRenderingSettingsAndHeaderTests` lines 242, 301 and 360: drop `"160 BPM"` / `"120 BPM"` from the rendered-text lists. Keep the accessibility-label checks at 256 and 315; the drum ring still provides them.
  - The 390pt header containment test still passes.

## Step 7 — Gameplay transport bar

- [ ] `GameplayControlsView`:
  - Delete the preset members and range labels listed in the spec.
  - Rename `PracticeSettingsService.speedPresets` to `speedTickMarks`, now that the preset row (its last consumer, lines 232–240) is gone, and rename its test in `PracticeSettingsServiceTests`.
  - Add `speedReadout(reserved: Bool)` (gauge icon + readout, with the `"100.00% · 888 BPM"` width reserve only when `reserved`; it is the widest 3-digit-BPM readout, including off-grid speeds just above 100% such as `100.11% · 140 BPM`) and `speedSlider(width:)` (ticked `ToyboxSlider`, label "Speed, 25 to 150 percent").
  - Regular bar: `[transport][progress][speedReadout(reserved: true) + speedSlider(230)][click]`.
  - Compact single-row and two-row bars: the same speed group with `speedSlider(96)` in the old speed and fine-speed slots.
  - **Stacked bar:**
    - Row 1: transport and progress (unchanged).
    - Row 2: `speedReadout(reserved: false)`. Let it wrap; no `fixedSize` and no reserve.
    - Row 3: `speedSlider` flexible with `maxWidth: 230`, plus `clickButton`.
  - Replace `clickToggle` with `clickButton`, built on `ToyboxRoundIconButton(accessibilityLabel: "Metronome click", diameter: 52, prominent: isOn) { MetronomeClickGlyph(isOn:) }`. The private glyph view is framed 24 × 24pt. When off, it overlays a 3pt `theme.ink` diagonal capsule corner to corner inside that frame. Add `.accessibilityValue(isOn ? "On" : "Off")` and the `gameplayClickButton` identifier.
- [ ] `GameplayControlsViewTests`:
  - Preset tests (71, 123) become readout tests. The node labelled "Speed" with identifier `gameplaySpeedValue` has value "100%" at 1.0 and "75% · 105 BPM" at 0.75 (sample track BPM 140; derive it from `DrumTrack.sampleData.first!.bpm` and do not hard-code it).
  - The slider label is "Speed, 25 to 150 percent" and its value text is "75%".
  - Click: the node labelled "Metronome click" has value "Off" and AXHelp "Metronome click". A press enables the metronome at `effectiveBPM`, and the re-render reads "On".
  - New test: in the regular bar the slider frame's minX is identical at speed 1.0 and 0.75, so the readout reserve holds.
  - `speedValueRoundsNearStepSpeeds` (line 209, speed 1.15 − 0.0005) expects `"115% · 161 BPM"`, derived from the sample track's 140 BPM.
  - Regular-width and 390pt containment tests use the new label sets. The 390pt test's row-order checks become: Restart above "Speed" (readout), and readout above the slider. The slider and "Metronome click" share a row.
- [ ] `ToyboxTypeAccessibilityTests.stackedGameplayTransportFitsAtAccessibilityTextSizes`: keep the default case and add the same ≤ 334pt check with `practiceSettings.setSpeed(1.5)`, at `.large` and `.accessibility3`.
- [ ] Rename `GameplayControlsPresetLayoutTests.swift` to `GameplayControlsReadoutLayoutTests.swift`. The pbxproj has no entry for it, so the synchronized group picks up the rename.
  - Keep `idealSpeedWidth`, retargeted to `ToyboxType.rubik(19, weight: .black)`, and `assertSpeedReadoutSingleLine`, which now checks the AX value rather than the label. Delete `assertPresetsSingleLine`.
  - At 1280 × 832, the readout is single-line and not squeezed at both 1.0 ("100%") and 0.75 ("75% · 105 BPM").
  - At 334pt and `.accessibility3`, speed 1.5:
    - Measure the complete `"150% · 210 BPM"` in the same font, wrapped at the readout frame's width, using a hosted reference text with `fixedSize(horizontal: false, vertical: true)`. The readout frame's height must be ≥ that height − 1, so it is not truncated.
    - The readout frame's `minY` must be above the slider's and the click button's `maxY` (bottom-left origin), with no overlap, and every frame stays within 334pt.
- [ ] `ComponentRefactoringTests`:
  - Lines 183–202: the rendered-text list becomes `["100%", "0:45", "3:00"]`. The label list drops "Speed presets", the four "Speed N percent", "Fine speed, …" and "Click off", and gains "Speed", "Speed, 25 to 150 percent" and "Metronome click".
  - Lines 216–242: at speed 0.5, assert the full `"50% · 70 BPM"` for Thunder Beat (140 BPM; derive it from the track), and keep the `"3:00"` check.
- [ ] `GameplayViewTests` line 586: the same label swap.
- [ ] `GameplayStateGalleryTests` still passes. Its PNGs now show the new bar and header.

## Step 8 — Guidance

- [ ] `CLAUDE.md` Toybox section:
  - The semantic role list gains level, drum and destination (as `toyboxCandy` extensions), `paleTint`, `tintedCardOutline` and `tick`.
  - Design rules: one colour per level, drum and destination; pads show only existing charts; icon-only buttons get a VoiceOver label plus a macOS `.help` tooltip; `Difficulty.color` is legacy and must not be extended.
  - Shared paths list `ToyboxConfetti`.
  - The gameplay line notes: no tempo chip, a ticked slider and no presets, the speed readout via `PracticeSettingsService.speedReadout`, and the round metronome click button.
- [ ] Do not touch the Engraved / Ink guidance (HPA-1070 owns that).

## Verification commands

Run these in order and sequentially, with one `xcodebuild` at a time on `./DerivedData`. The focused hosted suites come first, so layout and raster failures show up before the long serial runs.

```sh
swiftlint lint
# 1. Focused hosted suites touched by this ticket
xcodebuild test -project Virgo.xcodeproj -scheme Virgo -destination 'platform=macOS' -configuration Debug \
  -only-testing:VirgoTests/ToyboxDesignSystemTests -only-testing:VirgoTests/ToyboxSongPiecesTests \
  -only-testing:VirgoTests/ToyboxDifficultyPadsTests -only-testing:VirgoTests/ToyboxDrumRingTests \
  -only-testing:VirgoTests/ToyboxControlsTests -only-testing:VirgoTests/ToyboxActionsTests \
  -only-testing:VirgoTests/ToyboxDockTests \
  -only-testing:VirgoTests/ToyboxDisplayComponentsTests -only-testing:VirgoTests/ToyboxTypeAccessibilityTests \
  -only-testing:VirgoTests/GameplayControlsViewTests -only-testing:VirgoTests/GameplayControlsReadoutLayoutTests \
  -only-testing:VirgoTests/GameplayHeaderViewTests -only-testing:VirgoTests/PracticeSettingsServiceTests \
  -only-testing:VirgoTests/GameplayViewModelSpeedTests -only-testing:VirgoTests/ComponentRefactoringTests \
  -parallel-testing-enabled NO ONLY_ACTIVE_ARCH=NO CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO \
  -derivedDataPath ./DerivedData
# 2. Full serial suites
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
   - the new theme, card tint, pad, dock, tooltip, confetti, tick, readout and click tests
   - `ToyboxTypeAccessibilityTests` (stacked transport ≤ 334pt at `.accessibility3`)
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
6. `stop_app_sim`, then `launch_app_sim` with `["-UITesting", "-appearanceMode", "dark"]`. The relaunch builds a fresh `MainMenuView` on the start screen, so `tap` `startButton` again and `wait_for_ui` until `dockCard` appears. Then repeat 3–5 against **Songs grid · Dark**:
   - The dock card is `#2C2542` with a `#7D72A3` outline.
   - The selected pill is light (`#F7F3FF`) with dark text.
   - Tiles have the same candy colours as Light.

### C. Gameplay, Light (XcodeBuildMCP, iPad simulator)

These steps use the regular single-row bar, which needs a full-width landscape iPad window. The stacked 334pt layout is covered by the hosted containment tests in gate A2.

1. Relaunch with `["-UITesting", "-appearanceMode", "light"]`. `-UITesting` seeds Thunder Beat if it is missing on a fresh simulator; `-ResetState` is not needed. Navigate with `snapshot_ui` + `tap` / `type_text`: Start → Songs → search "Thunder Beat" → expand the row → pick the **Medium** chart, or the first chart the row offers.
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

1. Relaunch with `["-UITesting", "-appearanceMode", "dark"]` and repeat C1–C6 against **Gameplay · Dark**:
   - The level chip keeps its candy colour.
   - Inactive ticks are `#5B5178` and the active tick is light (`#F7F3FF`).
   - The click button when on is a light fill with a dark glyph.
   - The slider track is outlined in `#7D72A3`.

### E. Pieces with no live screen yet (hosted screenshots)

Difficulty pads, pale song tints, the tinted-card outline and confetti are not mounted on any built screen yet. Their parity is checked from the gallery PNGs.

1. Run `xcodebuild test … -only-testing:VirgoTests/ToyboxSongPiecesTests -only-testing:VirgoTests/ToyboxDesignSystemTests -only-testing:VirgoTests/ToyboxControlsTests -only-testing:VirgoTests/ToyboxDisplayComponentsTests` with `TEST_RUNNER_TOYBOX_ARTIFACT_DIR=<scratchpad>/toybox`. All pass.
2. Open `song-pieces-light.png` and `song-pieces-dark.png`. Compare the pads with the Songs grid boards:
   - flat rounded squares with no outline
   - E mint, M sky, H sun, EX tomato
   - dark letters
   - only present charts shown, with no dashed pad
3. Open `toybox-roles-light.png` and `toybox-roles-dark.png`:
   - The six `ToyboxCard(tint:)` samples match the board card fills listed in the spec.
   - In Dark they carry the lighter `#A99FCF` outline, visibly brighter than the plain card's `#7D72A3` outline next to them.
   - Level, drum and destination swatch rows match the spec tables.
4. Open `display-light.png` and `display-dark.png`. The confetti tile shows six outlined candy shapes, unclipped, with strokes of even width.
5. Open `controls-light.png` and `controls-dark.png`. The ticked slider matches the gameplay board's slider: grey ticks taller than the track; the active tick shows an ink tip above the knob and below the knob only where the knob's 2pt hard shadow (the mockup's own `box-shadow: 2px 2px 0`) does not cover it.

## Handoff

- The PR description lists any Step 0 baseline flakes.
- It records the deliberate deviations:
  - Dark tinted-card outline `#A99FCF` instead of the board's `#7D72A3`, to meet 3:1.
  - A reserved readout width, so there is a gap after "100%".
  - A slash drawn in code, because there is no `metronome.slash` symbol.
  - SF Symbols instead of the board's SVG glyphs.
