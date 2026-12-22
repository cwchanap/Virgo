# HPA-1098 — Toybox refresh: level colours, song tints, dock tiles and a lighter gameplay bar

2026-12-21 · Proposed · [HPA-1098](https://linear.app/cwchanap/issue/HPA-1098/ui-toybox-refresh-level-colours-song-tints-dock-tiles-and-a-lighter) · [Roadmap HPA-1012](https://linear.app/cwchanap/issue/HPA-1012/roadmap-toybox-ui-redesign-for-the-whole-app) · [Implementation plan](../plans/2026-12-21-hpa-1098-toybox-refresh.md)

Baseline: main `18ca37bc6134e4fc6a1ef049fbe2744219eeba58` (HPA-1013 foundations, HPA-1014 app shell and HPA-1018 gameplay are merged). Design source: the ticket image and its `toybox-lite-12-refresh.html` resource. Its four boards are **Songs grid · Light**, **Songs grid · Dark**, **Gameplay · Light** and **Gameplay · Dark**, all 1280 × 832. Inline styles in the HTML are the source for exact values. Where a value below disagrees with the HTML, the reason is stated.

## Goal and scope

Bring what is already built up to the 2026-12-19 design update: less text, more colour. That covers the shared Toybox pieces, the dock and gameplay. No behaviour changes: speed range, saved speed, metronome click and scoring stay as they are.

In scope:

1. **Theme roles**, in Light and Dark:
   - level colour
   - drum colour
   - destination colour
   - pale song tint
   - an outline for tinted cards
   - a slider tick colour

   `ToyboxCard` gains a `tint:` that pairs the pale fill with the tinted-card outline.
2. **Difficulty pads** take the level colour and show only the charts a song has. The dashed missing pad is deleted.
3. **Dock:** each icon sits on a 34pt rounded tile in its destination colour, in both the labelled row and the narrow icon-only row.
4. **Tooltips:** every icon-only button gets a macOS tooltip equal to its VoiceOver label. That means round icon buttons, the narrow dock row, the drum ring preview and the new click button. `ToyboxRoundIconButton` takes a custom icon, so the click button gets its label and tooltip from the same place.
5. **Confetti decoration:** a small view drawn in code, hidden from VoiceOver. It ships with a gallery preview only. Its consumers are Songs first-run (HPA-1015), Metronome (HPA-1022) and Settings (HPA-1024), which mount it in their own tickets.
6. **Gameplay:**
   - No tempo chip.
   - No speed preset buttons and no 25 / 150 slider end labels. The slider gets tick marks at 50, 75, 100 and 125%.
   - A gauge icon replaces the word Speed.
   - The readout shows "75% · 105 BPM" when the speed is not 100%.
   - A round metronome icon button replaces the Click toggle.
   - The difficulty chip uses the level colour.
7. Component previews, the Toybox section of `CLAUDE.md`, and every test that looked for presets, the Click label, the tempo chip or dashed pads.

Non-goals:

- Screens that are not built yet. Songs grid cards, Scores, Settings, Metronome and Results take these roles in their own tickets. The Songs grid board is the parity reference for the **dock and pads only**.
- The drum picture component and its art (HPA-1024, HPA-1097).
- The start screen.
- Deleting `Difficulty.color`. Engraved screens still read it, and the closeout ticket (HPA-1070) removes it. This ticket does not extend it.
- Slider snapping. The ticket says ticks only. The slider already moves in 5% steps, so each tick value is already reachable.
- No backward compatibility: `ToyboxDifficultyPads(tint:)`, `ToyboxCard(fill:)`, `GameplayHeaderView(practiceSettings:)`, `GameplayHeaderView.tempoText` and `PracticeSettingsService.formattedEffectiveBPM` are removed, and every caller changes in the same PR. No caller passes `ToyboxCard(fill:)` today.
- Security hardening and rare edge cases. One known ceiling: the readout reserves room for a 3-digit BPM.

## Architecture

### Theme roles (`Virgo/design/Toybox/`)

Candy hues are the same in Light and Dark, and text on candy is always `textOnCandy`. Role mappings that only pick a candy are therefore plain `toyboxCandy` extensions in `ToyboxCandy.swift`, next to the existing `TimingAccuracy.toyboxCandy`. They are part of the theme module and not of `Difficulty`'s legacy `color`.

| Role | Mapping |
|---|---|
| `Difficulty.toyboxCandy` | easy → mint, medium → sky, hard → sun, expert → tomato |
| `DrumType.toyboxCandy` | kick → tomato, snare → sky, tom1/tom2/tom3 → mint, crash → pink, ride → grape, hiHat/hiHatPedal/cowbell → sun |
| `AppDestination.toyboxCandy` | songs → tomato, metronome → sky, scores → sun, settings → grape |

Level colours reuse the judgment palette on purpose. A level always shows its letter or name, so colour is never the only cue.

Roles that change between modes go into `ToyboxThemeHex` / `ToyboxTheme`, so unit tests can assert exact hex values.

| `ToyboxThemeHex` field | Light | Dark | Source |
|---|---|---|---|
| `paleTintOpacity` (Double) | 0.16 | 0.22 | ticket: "about 16% over white / about 22% over the card colour" |
| `tintedCardOutline` | `0x17131F` | `0xA99FCF` | see below |
| `tick` | `0xB9B2C9` | `0x5B5178` | gameplay boards, inactive slider ticks |

`ToyboxThemeHex.paleTint(_ candy: ToyboxCandy) -> UInt32` returns `round(card + (candy − card) × paleTintOpacity)` per channel. Light `card` is white, so one formula covers both modes. It reproduces all twelve mockup card fills exactly:

- Light: `FFE7E2` tomato, `DFF8F2` mint, `FFF8E0` sun, `E7F3FF` sky, `FFEEF7` pink, `F3EFFF` grape.
- Dark: `5A3444` tomato, `2E4C5A` mint, `5A4B41` sun, `3A446C` sky, `5A3D61` pink, `4B3F6C` grape.

`ToyboxTheme` exposes `paleTint(_:) -> Color`, `tintedCardOutline` and `tick`.

**`ToyboxCard(tint:)`.** `ToyboxCard` replaces its unused `fill: Color?` with `tint: ToyboxCandy? = nil`. A tinted card resolves `fill: theme.paleTint(tint)` and `outlineColor: theme.tintedCardOutline` together. Pale tint and its outline are one invariant, and this makes it impossible for a screen to pass the pale fill and silently keep the failing Dark outline. The two inputs are kept separate:

- A tint always picks the outline **colour** (`tintedCardOutline`), dashed or not.
- `isDashed` only picks the dash pattern and width (`dashedOutlineWidth`). `.toyboxSlab` already takes colour, width and dash separately.
- `unavailableOutline` stays the colour only for an *untinted* dashed card. A dashed tinted card in Dark would otherwise fall back to `#7D72A3`, which is 1.91:1 on sun.

**Tinted-card outline.** The Dark board draws tinted cards with the normal Dark outline `#7D72A3`. Against the six Dark pale tints that gives only 1.91 to 2.39 : 1, below the ticket's 3:1 floor. Following the ticket ("lighten the outline there"), `tintedCardOutline` in Dark is `#A99FCF`. Its worst case is 3.40 : 1 against sun `5A4B41`, and it is 5.89 : 1 against the plain Dark card. Light keeps ink (15.5 : 1 or more). The role is defined and tested here. HPA-1015 is the first screen that draws tinted cards.

### Difficulty pads (`ToyboxDifficultyPads.swift`)

- Drop the `tint` parameter. Each pad fills with `difficulty.toyboxCandy.color`.
- Iterate only the difficulties present in `available`, in `sortOrder`. `missingPad` and the "…, unavailable" labels are deleted.
- In interactive mode the 44 × 44 slots now exist only for present charts.
- The summary label is unchanged ("Charts: Hard, Expert", "Charts: None").

### Dock (`ToyboxDock.swift`, `ToyboxMetrics.swift`)

- `symbol(destination)` becomes a tile:
  - The glyph is at 21pt in `theme.textOnCandy`.
  - It is centred in a 34 × 34 `RoundedRectangle(cornerRadius: 11)` filled with `destination.toyboxCandy.color`.
  - The tile is the same in Light and Dark and whether selected or not. The selected button keeps its ink pill, and only the label text inverts.
- Labelled row padding goes from 20 / 20 to **9 leading, 18 trailing**, as on the board (`padding:0 18px 0 9px`). This replaces `dockLabelHorizontalPadding` with `dockLabelLeadingPadding` and `dockLabelTrailingPadding`.
- Add `dockIconTileSize = 34`. The tile radius reuses `chipRadius` (11).
- The icon-only row keeps `dockIconButtonWidth = 64`. The 34pt tile fits, so the 320pt fit check still holds.
- Both rows keep the tile's default 9pt vertical breathing room, `(dockButtonHeight − dockIconTileSize) / 2`, inside the 52pt min frame so the selection pill remains visible when the tile scales with Dynamic Type. Default icon-row metrics stay 64 × 52 / 284pt row.
- Both rows add `.help(destination.title)` under `#if os(macOS)`.
- The glyph stays `AppDestination.systemImage`. The board's custom SVGs are only references for the shape. SF Symbols are already the app's icon source.

### Tooltips

macOS `.help(_:)` sets both the hover tooltip and AXHelp. It is applied under `#if os(macOS)`, so iPad accessibility hints do not change.

- `ToyboxRoundIconButton` becomes `ToyboxRoundIconButton<Icon: View>`. It takes `@ViewBuilder icon: () -> Icon` and keeps `init(systemImage:…) where Icon == Image`, so existing callers do not change. This is the same pattern as `ToyboxSelectableRow`.
  - Its body adds `.help(accessibilityLabel)`. This covers back, restart, play/pause, skip, the click button and every future round button.
  - The accessibility label and tooltip are wired once, also for composite glyphs.
- The `ToyboxDrumRing` preview `Button` adds `.help(preview.accessibilityLabel)`.
- The dock and the gameplay click button are described in their own sections.

### Confetti (`Virgo/components/Toybox/ToyboxConfetti.swift`, new)

`ToyboxConfetti()` fills the frame it is given with six fixed shapes at fixed unit-space positions:

- circle, rounded square, triangle, capsule, star and ring
- one per candy, in palette order
- each rotated by a fixed 8° to 25°
- fill is the candy colour; outline is `theme.outline` at 2.5pt

It has no input and no randomness. Shapes have fixed point sizes (28 to 44pt), so strokes never stretch with the frame. Shape centres sit at fixed unit-space positions inside `0.08...0.92` of the frame, so shapes do not clip at the edges for any reasonable consumer frame. Renders are deterministic and testable. It applies `.accessibilityHidden(true)` and `.allowsHitTesting(false)`, and resolves the outline from `@Environment(\.colorScheme)`.

Consumers decide its frame and z-order. Size it in their tickets. The preview lives in `ToyboxDisplayGallerySection` next to the stickers.

### Gameplay header (`GameplayHeaderView.swift`)

- Delete `tempoChip`, `tempoText` and the `practiceSettings` property and init parameter. The header no longer observes speed. `GameplayView` stops passing it.
- `difficultyChip` uses `.candy(chart.difficulty.toyboxCandy)`.
- Regular, short-height and compact layouts lose the tempo chip slot. The compact row becomes the difficulty chip only.
- The drum ring keeps the chart's own BPM. It reads `PracticeSettingsService.roundedBPMText(chart.bpm)`, which moved from the header.

### Speed readout text (`PracticeSettingsService.swift`)

One formatter is shared with results (HPA-1021 shows the same wording on its speed chip):

```swift
nonisolated static func isFullSpeed(_ multiplier: Double) -> Bool   // moved from GameplayViewModel.isFullSpeed, body unchanged
nonisolated static func roundedBPMText(_ value: Double) -> String   // moved from GameplayHeaderView.roundedTempoText
nonisolated static func speedReadout(speed: Double, baseBPM: Double) -> String
// isFullSpeed(speed) → "100%"
// otherwise "\(percent)% · \(roundedBPMText(baseBPM * speed)) BPM", where percent is
//   roundedBPMText(speed * 100), unless that reads "100": then the percent is
//   formatted with up to two decimals, trailing zeros trimmed (0.996 → "99.6")
```

- All three functions are `nonisolated`. They are pure, and `PracticeSettingsService` is `@MainActor`.
- **One full-speed rule, shared with gameplay.** `isFullSpeed` (`abs(multiplier − 1) < 0.0001`) moves from `GameplayViewModel` to `PracticeSettingsService`, with its body unchanged. Its three callers in `GameplayViewModel+Playback` and `+SpeedControl` and its test change with it.
  - The readout says "100%" exactly when gameplay treats the run as full speed (best-score eligibility, BGM rate). Scoring does not change.
  - Speeds such as 0.996 are not quantized to the slider grid on load or `setSpeed`, so they can be saved. They show the tempo actually played: "99.6% · 139 BPM", while the ring keeps the chart's 140.
  - Two decimals are always enough. Any speed that is not full speed differs from 1 by at least 0.0001, which is 0.01 percentage points.
- The percent and the BPM go through `roundedBPMText` (the two-decimal case uses a POSIX `%.2f`), so NaN, infinity and out-of-range values never trap. A direct `Int(...)` would trap, so it is not used here; `formattedSpeed` was deleted with its test and its near-step rounding case moved into the `speedReadout` tests.
- `formattedEffectiveBPM` is deleted. Only a test called it, and its `Int(...)` traps on non-finite input.
- `speedPresets` is renamed to `speedTickMarks` (same values: 0.50, 0.75, 1.00, 1.25), because there are no presets any more.

### Gameplay transport bar (`GameplayControlsView.swift`)

The layout ladder from HPA-1018 stays (regular, stacked, compact single row, compact two row), and so do its short-height fixes. The contents of the speed and click slots change. The stacked bar gets a new row split so it still fits 334pt.

- **Deleted:** `presetControl`, `flexiblePresetControl`, `presetOptions`, `presetSelection` and `stackedSpeedRow`. Also the 25 / 150 range labels and the `showsRangeLabels` split (`compactFineSpeedSection` becomes `speedSlider`).
- **Speed pieces:**
  - `speedReadout`: `Image(systemName: "gauge.with.needle")` at 26pt, hidden from VoiceOver, plus the readout text (Rubik 19 black, monospaced digits).
  - `speedSlider(width:)`: the ticked slider.
- **Where they go in each layout:**
  - **Regular bar:** one row, `[transport][progress][gauge + reserved readout + 230pt slider][click]`.
  - **Compact single-row and two-row bars:** the same speed group with the 96pt slider they already use, so short-height layouts do not grow.
  - **Stacked bar (334pt and `.accessibility3`):**
    - Row 1: transport and progress, as today.
    - Row 2: `[gauge + readout]` with **no** reserved width. The slider is not on this row, so it cannot move. The readout may wrap to two lines at accessibility sizes.
    - Row 3: `[slider (flexible, max 230pt) + click]`, which is 230 + 12 + 52 + padding ≈ 306pt.
    - This replaces the old presets row. The ≤ 334pt width checks at `.large` and `.accessibility3` keep passing.
- **Readout:**
  - Shows `speedReadout(speed:baseBPM: track.bpm)`.
  - Accessibility label "Speed", value = readout text, identifier `gameplaySpeedValue` (kept).
  - In the single-row layouts the slider sits right after the readout. There the readout reserves the width of the hidden template `"100.00% · 888 BPM"` (leading aligned, same font), the widest 3-digit-BPM readout, including off-grid speeds just above 100% (e.g. `100.11% · 140 BPM`, which is wider than `99.99%`), so the slider never moves under the pointer while the readout grows from "100%" to "75% · 105 BPM". The cost is a gap after "100%" at full speed, which the board does not show.
  - The stacked bar has no reserve, because its slider is on its own row.
  - `ponytail:` a 4-digit effective BPM overflows the reserve. Widen the template if such charts appear.
- **Slider:**
  - `ToyboxSlider(…, ticks: PracticeSettingsService.speedTickMarks)`. Same range, same 0.05 step, same `onSpeedChange` binding and debounce.
  - Label "Speed, 25 to 150 percent". Value text unchanged ("75%").
  - Width: 230pt in the regular bar, flexible up to 230pt in the stacked bar, and 96pt in the compact bars.
- **Click button:**
  - `ToyboxRoundIconButton(accessibilityLabel: "Metronome click", diameter: 52, prominent: isOn) { MetronomeClickGlyph(isOn:) }`. It inherits the label and the macOS tooltip.
  - `MetronomeClickGlyph` is a small private view framed at 24 × 24pt. It shows `metronome.fill` when on and `metronome` when off.
  - When off, a 3pt `theme.ink` diagonal capsule is drawn from corner to corner of that 24pt frame, over the glyph. It does not span the 52pt circle. SF Symbols has no `metronome.slash`.
  - Accessibility value "On" or "Off", identifier `gameplayClickButton`.
  - The action keeps today's logic: `metronome.toggle(bpm: effectiveBPM, timeSignature:)`.
  - Board: on = ink fill and white glyph; off = card fill.

### Slider ticks (`ToyboxSlider.swift`)

- New `ticks: [Double] = []` init parameter.
- Each tick is a 3 × 34pt capsule (y 5–39 of the 44pt control) centred vertically, drawn **behind** the track at `knobCenterX` for that value. The knob's travel maths places it, so a tick lines up exactly with the knob at that value.
  - The 30pt knob (y 7–37) covers the active tick except for 2pt tips above and below it. That matches the board: ticks `top:5px; height:34px`, knob `top:7px; height:30px`. Tick geometry is unchanged; the knob's 2pt hard shadow covers the lower 2pt tip, as on the board.
- Two pure helpers on `ToyboxSliderMath`, unit-tested directly:
  - `visibleTicks(_:in:)` keeps only finite ticks inside `range`, deduplicated in first-seen order because the values are the `ForEach` IDs.
  - `isActiveTick(_:value:in:step:)` is true when `value` lies in the closed interval `(tick − half)...(tick + half)`, where `half` is half of the finite `step > 0`, else half of a tenth of the range. Non-finite `tick`, `value` or `half` returns false. An interval test is used because `abs(0.775 − 0.75)` is `0.025000000000000022` in Double, so an `abs(…) ≤ 0.025` check would reject the boundary.
  - These are painting helpers only. `adjusted` and the drag, keyboard and VoiceOver maths are not touched.
- Colour is `theme.ink` for the active tick, otherwise `theme.tick`. This matches the board, where the active tick is ink and the others are grey.
- Ticks are decorative. The slider already ignores children for accessibility.
- Keyboard, drag and VoiceOver maths are unchanged.

### File map

| File | Change |
|---|---|
| `Virgo/design/Toybox/ToyboxTheme.swift` | `paleTintOpacity`, `tintedCardOutline`, `tick`; `paleTint(_:)` |
| `Virgo/design/Toybox/ToyboxCandy.swift` | `Difficulty` / `DrumType` / `AppDestination` `.toyboxCandy` |
| `Virgo/design/Toybox/ToyboxMetrics.swift` | dock tile and padding metrics |
| `Virgo/components/Toybox/ToyboxDifficultyPads.swift` | level colour; present pads only |
| `Virgo/components/Toybox/ToyboxDock.swift` | tiles; tooltips |
| `Virgo/components/Toybox/ToyboxButtons.swift` | generic round icon `Icon`, `.help` |
| `Virgo/components/Toybox/ToyboxCard.swift` | `fill:` → `tint:` |
| `Virgo/components/Toybox/ToyboxDrumRing.swift` | preview `.help` |
| `Virgo/components/Toybox/ToyboxSlider.swift` | `ticks`; `visibleTicks`, `isActiveTick` |
| `Virgo/components/Toybox/ToyboxConfetti.swift` | new |
| `Virgo/components/Toybox/Previews/ToyboxColorRolesGallerySection.swift` | new: level, drum, destination and pale-tint swatches, tinted cards |
| `Virgo/components/Toybox/Previews/*` (existing) | pads, ticks, confetti (display section), click button; the feedback gallery's chips use `Difficulty.medium.toyboxCandy` and `speedReadout`; `ToyboxGallery` lists the new section |
| `Virgo/components/GameplayHeaderView.swift` | tempo chip removed, level chip |
| `Virgo/components/GameplayControlsView.swift` | presets out, readout, ticks, click button |
| `Virgo/services/PracticeSettingsService.swift` | `isFullSpeed`, `roundedBPMText`, `speedReadout`, `speedTickMarks` |
| `Virgo/viewmodels/GameplayViewModel+Playback.swift`, `+SpeedControl.swift` | call `PracticeSettingsService.isFullSpeed` |
| `Virgo/views/GameplayView.swift` | header call drops `practiceSettings` |
| `CLAUDE.md` | Toybox section |

### Trade-offs

- **Candy extensions, not new theme fields, for level, drum and destination.** The hues do not change with the mode, so a `ToyboxTheme` field would duplicate the same value twice. The extension pattern already exists for judgments.
- **A reserved readout width over a tight "100%"** in the single-row bars. A slider that moves under the pointer is worse than a gap. The stacked bar avoids both by putting the slider on its own row.
- **A new colour-roles gallery section, not a bigger foundations section.** `ToyboxFoundationsGallerySection` is at 273 lines, near SwiftLint's 300-line type-body limit, and its test rasterizes a fixed 1280 × 1840 canvas with ground-only borders. A separate section keeps both limits intact.
- **The slash is drawn, not an SF Symbol.** There is no `metronome.slash` on macOS 14 or iPadOS 17.5, which was checked against SF Symbols.
- **Confetti is built before its consumers.** The ticket puts it in this scope. It stays at one small file plus a preview, with no configuration surface.

## Test impact

All tests are unit tests on macOS (Swift Testing). No golden, `DrumNotation` package or UI-test target changes: `VirgoUITests` does not reference presets, Click, tempo chip or pads, which was checked with grep.

- `ToyboxDesignSystemTests`:
  - exact hex for `paleTint` (12 values above), `tintedCardOutline` and `tick`
  - the full level, drum and destination maps
  - dark `tintedCardOutline` ≥ 3:1 against all six Dark pale tints, using WCAG relative luminance in the test
  - `ToyboxCard(tint: .sun)` in Dark rasterizes its outline as `#A99FCF` and its fill as `5A4B41`. The dashed variant (`tint: .sun, isDashed: true`) paints its dashes in `#A99FCF` too.
  - the new colour-roles gallery rasterizes in Light and Dark (`toybox-roles-light.png` and `toybox-roles-dark.png`) on its own canvas with ground-only borders; the foundations canvas is unchanged
- `ToyboxSongPiecesTests`:
  - pads render only present charts, with no "…, unavailable" label. The two-button check uses the dictionary initializer with a non-nil `onSelect`, because the set initializer makes one combined summary element. The summary label ("Charts: Hard, Expert") is asserted separately.
  - a raster samples a small interior patch about 13pt above each pad's centre, clear of the letter and the rounded corners, equal to its level candy
  - gallery calls drop `tint:`
- `ToyboxControlsTests`:
  - `visibleTicks` drops NaN, ±infinity, out-of-range and duplicate values.
  - `isActiveTick` at step 0.05 holds at both closed ends (0.725 and 0.775 for the 0.75 tick) and fails just outside (0.72 and 0.78). With `step: nil` it falls back to a tenth of the range; non-finite inputs and an overflowing implicit width return false.
  - A raster of the ticked slider at value 1.0, on a 230 × 44pt canvas at 1× (the raster helpers give one pixel per point), samples pixel row 6. That row is inside the tick tip (5–7pt), above the knob's top at 7pt and the track at 13pt. Expect ink at the 1.0 tick's centre column and `tick` at the 0.5 tick's, in Light and Dark.
  - Keyboard and VoiceOver steps are unchanged.
- `ToyboxActionsTests`:
  - **Every** hosted round icon button exposes AXHelp equal to its label. The gallery repeats "Restart" and "Pause", so the test walks every element rather than taking the first label match.
  - `HostedAccessibilityElementFrameInfo` and `HostedAccessibilityNodeInfo` gain `help: String?`, read via `accessibilityHelp`.
  - A `ToyboxRoundIconButton` built with a custom `icon` exposes the same label and help.
- `ToyboxSongPiecesTests` also checks that the drum ring preview button exposes AXHelp equal to its label.
- `ToyboxAppShellTests`:
  - updated dock metrics
  - the raster 14pt toward the leading edge from each tile centre (3pt inside the tile edge, vertically centred, clear of the glyph and the corner arc) equals its destination candy, in Light and Dark, labelled and icon-only
  - dock buttons expose AXHelp
- `GameplayControlsViewTests`:
  - preset tests are replaced by readout tests ("100%" and "75% · 105 BPM" for the label "Speed")
  - the slider label changes to "Speed, 25 to 150 percent"
  - click button label and value "Off", a press toggles the metronome with the effective BPM, then "On", and AXHelp is present
  - the slider frame is identical at 100% and 75% speed in the regular bar
  - `speedValueRoundsNearStepSpeeds` (speed 1.15 − 0.0005) expects "115% · 161 BPM" for the 140 BPM sample track
  - the 390pt containment test uses the new labels and row order: transport, then readout, then slider and click
- `GameplayControlsPresetLayoutTests` is renamed to `GameplayControlsReadoutLayoutTests`. It keeps its hosted reference-text measuring helper (retargeted to Rubik 19 black) and replaces the preset assertions with:
  - At 1280 wide, the readout is single-line and not squeezed for both "100%" and "75% · 105 BPM".
  - At 334pt with `.accessibility3` and speed 1.5 ("150% · 210 BPM"), the readout frame's height is at least the height of the complete text wrapped at the readout's width, so it is not truncated. Its frame sits fully above the slider and click row, with no overlap, and everything stays inside 334pt. An accessibility value alone cannot catch visual truncation.
- `GameplayHeaderViewTests`:
  - tempo tests move to `PracticeSettingsServiceTests` as `speedReadout` and `roundedBPMText` tests, keeping the NaN, infinity and fractional cases, plus `speed` NaN and infinity. They also pin `(0.996, 140)` → "99.6% · 139 BPM" and the `isFullSpeed` drift case `(1.00005, 140)` → "100%".
- `GameplayViewModelSpeedTests`' `isFullSpeed` test calls `PracticeSettingsService.isFullSpeed`, with the same cases.
  - the header at 75% has no "BPM at" and no "· BPM" label
  - the difficulty chip label is unchanged
  - the rendered-text list at line 111 drops "160 BPM". The drum ring paints bare "160" and puts "160 BPM" only on its accessibility label.
- `SwiftUIRenderingSettingsAndHeaderTests` lines 242, 301 and 360: drop "160 BPM" / "120 BPM" from the **rendered-text** lists. The accessibility-label checks at 256 and 315 still pass from the drum ring.
- `PracticeSettingsServiceTests`: `formattedEffectiveBPM` tests deleted; presets test renamed for `speedTickMarks`.
- `ToyboxTypeAccessibilityTests.stackedGameplayTransportFitsAtAccessibilityTextSizes` keeps its default-speed case and adds the same ≤ 334pt check at speed 1.5 (long readout), at `.large` and `.accessibility3`.
- `ComponentRefactoringTests`:
  - Lines 183–202: the visible-text list uses "100%" and drops "SPEED", "50", "75", "125", "25", "150" and "Click off". The accessibility list drops "Speed presets", "Fine speed, …" and "Click off", and gains "Speed", "Speed, 25 to 150 percent" and "Metronome click".
  - Lines 216–242: the 0.5-speed test expects the full "50% · 70 BPM" for the 140 BPM sample track and keeps its "3:00" duration check.
- `GameplayViewTests` line 586: the same label swap.
- Gallery screenshot suites keep writing Light and Dark PNGs for parity checks:
  - `ToyboxDesignSystemTests`, `ToyboxControlsTests`, `ToyboxActionsTests` and `ToyboxSongPiecesTests` write to `TOYBOX_ARTIFACT_DIR`, passed as `TEST_RUNNER_TOYBOX_ARTIFACT_DIR`.
  - `GameplayStateGalleryTests` writes to `VIRGO_SCREENSHOT_DIR`, passed as `TEST_RUNNER_VIRGO_SCREENSHOT_DIR`.
