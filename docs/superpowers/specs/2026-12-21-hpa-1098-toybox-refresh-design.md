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
2. **Difficulty pads** take the level colour and show only the charts a song has. The dashed missing pad is deleted.
3. **Dock:** each icon sits on a 34pt rounded tile in its destination colour, in both the labelled row and the narrow icon-only row.
4. **Tooltips:** every icon-only button gets a macOS tooltip equal to its VoiceOver label. That means round icon buttons, the narrow dock row, the drum ring preview and the new click button.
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
- No backward compatibility: `ToyboxDifficultyPads(tint:)`, `GameplayHeaderView(practiceSettings:)`, `GameplayHeaderView.tempoText` and `PracticeSettingsService.formattedEffectiveBPM` are removed, and every caller changes in the same PR.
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
- Both rows add `.help(destination.title)` under `#if os(macOS)`.
- The glyph stays `AppDestination.systemImage`. The board's custom SVGs are only references for the shape. SF Symbols are already the app's icon source.

### Tooltips

macOS `.help(_:)` sets both the hover tooltip and AXHelp. It is applied under `#if os(macOS)`, so iPad accessibility hints do not change.

- `ToyboxRoundIconButton` adds `.help(accessibilityLabel)`. This covers back, restart, play/pause, skip and every future round button.
- The `ToyboxDrumRing` preview `Button` adds `.help(preview.accessibilityLabel)`.
- The dock and the gameplay click button are described in their own sections.

### Confetti (`Virgo/components/Toybox/ToyboxConfetti.swift`, new)

`ToyboxConfetti()` fills the frame it is given with six fixed shapes at fixed unit-space positions:

- circle, rounded square, triangle, capsule, star and ring
- one per candy, in palette order
- each rotated by a fixed 8° to 25°
- fill is the candy colour; outline is `theme.outline` at 2.5pt

It has no input and no randomness. Positions are constants, so renders are deterministic and testable. It applies `.accessibilityHidden(true)` and `.allowsHitTesting(false)`, and resolves the outline from `@Environment(\.colorScheme)`.

Consumers decide its frame and z-order. Size it in their tickets.

### Gameplay header (`GameplayHeaderView.swift`)

- Delete `tempoChip`, `tempoText` and the `practiceSettings` property and init parameter. The header no longer observes speed. `GameplayView` stops passing it.
- `difficultyChip` uses `.candy(chart.difficulty.toyboxCandy)`.
- Regular, short-height and compact layouts lose the tempo chip slot. The compact row becomes the difficulty chip only.
- The drum ring keeps the chart's own BPM. It reads `PracticeSettingsService.roundedBPMText(chart.bpm)`, which moved from the header.

### Speed readout text (`PracticeSettingsService.swift`)

One formatter is shared with results (HPA-1021 shows the same wording on its speed chip):

```swift
static func roundedBPMText(_ value: Double) -> String         // moved from GameplayHeaderView.roundedTempoText
static func speedReadout(speed: Double, baseBPM: Double) -> String
// speed rounds to 100% → "100%"; otherwise "75% · 105 BPM"
```

- BPM is `roundedBPMText(baseBPM × speed)`, which never traps on NaN, infinity or out-of-range values.
- The percent uses the existing `formattedSpeed` rounding.
- "At 100%" means the rounded percent equals 100, the same test the chip used (`abs(speed − 1) < 0.0001`, rounded through percent).
- `formattedEffectiveBPM` is deleted. Only a test called it, and its `Int(...)` traps on non-finite input.
- `speedPresets` is renamed to `speedTickMarks` (same values: 0.50, 0.75, 1.00, 1.25), because there are no presets any more.

### Gameplay transport bar (`GameplayControlsView.swift`)

The layout ladder from HPA-1018 stays (regular, stacked, compact single row, compact two row), and so do its short-height fixes. Only the contents of the speed and click slots change.

- **Deleted:** `presetControl`, `flexiblePresetControl`, `presetOptions`, `presetSelection` and `stackedSpeedRow`. Also the 25 / 150 range labels and the `showsRangeLabels` split (`compactFineSpeedSection` becomes `speedSlider`).
- **Speed group** (`speedSection`):
  - an `HStack(spacing: 10)` of `Image(systemName: "gauge.with.needle")` at 26pt, hidden from VoiceOver
  - the readout: Rubik 19 black, monospaced digits
  - the slider
- **Readout:**
  - Shows `speedReadout(speed:baseBPM: track.bpm)`.
  - Accessibility label "Speed", value = readout text, identifier `gameplaySpeedValue` (kept).
  - Reserves the width of the hidden template `"150% · 888 BPM"` (leading aligned, same font). This way the slider never moves under the pointer while the readout grows from "100%" to "75% · 105 BPM". The cost is a gap after "100%" at full speed, which the board does not show.
  - `ponytail:` a 4-digit effective BPM overflows the reserve. Widen the template if such charts appear.
- **Slider:**
  - `ToyboxSlider(…, ticks: PracticeSettingsService.speedTickMarks)`. Same range, same 0.05 step, same `onSpeedChange` binding and debounce.
  - Label "Speed, 25 to 150 percent". Value text unchanged ("75%").
  - Width 230pt in the regular and stacked bars, as on the board. The compact bars keep the narrower width they already use, so short-height layouts do not grow.
- **Click button:**
  - A `Button` styled with `ToyboxRoundIconButtonStyle(diameter: 52, prominent: isOn)`.
  - Glyph: `metronome.fill` when on and `metronome` when off. SF Symbols has no `metronome.slash`, so when off a 3pt `theme.ink` diagonal slash is drawn over the glyph in code.
  - Accessibility label "Metronome click", value "On" or "Off", identifier `gameplayClickButton`, plus `.help("Metronome click")` on macOS.
  - The action keeps today's logic: `metronome.toggle(bpm: effectiveBPM, timeSignature:)`.
  - Board: on = ink fill and white glyph; off = card fill.

### Slider ticks (`ToyboxSlider.swift`)

- New `ticks: [Double] = []` init parameter.
- Each tick is a 3 × 34pt capsule centred vertically, drawn **behind** the track at `knobCenterX` for that value. The knob's travel maths places it, so a tick lines up exactly with the knob at that value.
- Colour is `theme.ink` when the tick is within `step / 2` of the current value, otherwise `theme.tick`. This matches the board, where the active tick is ink and the others are grey.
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
| `Virgo/components/Toybox/ToyboxButtons.swift` | round icon `.help` |
| `Virgo/components/Toybox/ToyboxDrumRing.swift` | preview `.help` |
| `Virgo/components/Toybox/ToyboxSlider.swift` | `ticks` |
| `Virgo/components/Toybox/ToyboxConfetti.swift` | new |
| `Virgo/components/Toybox/Previews/*` | pads, swatches, ticks, confetti, click button |
| `Virgo/components/GameplayHeaderView.swift` | tempo chip removed, level chip |
| `Virgo/components/GameplayControlsView.swift` | presets out, readout, ticks, click button |
| `Virgo/services/PracticeSettingsService.swift` | `roundedBPMText`, `speedReadout`, `speedTickMarks` |
| `Virgo/views/GameplayView.swift` | header call drops `practiceSettings` |
| `CLAUDE.md` | Toybox section |

### Trade-offs

- **Candy extensions, not new theme fields, for level, drum and destination.** The hues do not change with the mode, so a `ToyboxTheme` field would duplicate the same value twice. The extension pattern already exists for judgments.
- **A reserved readout width over a tight "100%".** A slider that moves under the pointer is worse than a gap.
- **The slash is drawn, not an SF Symbol.** There is no `metronome.slash` on macOS 14 or iPadOS 17.5, which was checked against SF Symbols.
- **Confetti is built before its consumers.** The ticket puts it in this scope. It stays at one small file plus a preview, with no configuration surface.

## Test impact

All tests are unit tests on macOS (Swift Testing). No golden, `DrumNotation` package or UI-test target changes: `VirgoUITests` does not reference presets, Click, tempo chip or pads, which was checked with grep.

- `ToyboxDesignSystemTests`:
  - exact hex for `paleTint` (12 values above), `tintedCardOutline` and `tick`
  - the full level, drum and destination maps
  - dark `tintedCardOutline` ≥ 3:1 against all six Dark pale tints, using WCAG relative luminance in the test
- `ToyboxSongPiecesTests`:
  - pads render only present charts, with no "…, unavailable" label
  - a raster samples each pad centre equal to its level candy
  - gallery calls drop `tint:`
- `ToyboxControlsTests`: the slider with ticks renders a `tick`-coloured pixel at an inactive tick x and an ink pixel at the active one, and keyboard and VoiceOver steps are unchanged.
- `ToyboxActionsTests`: hosted round icon buttons expose AXHelp equal to their label. `HostedAccessibilityNodeInfo` gains a `help` field read via `accessibilityHelp`.
- `ToyboxAppShellTests`:
  - updated dock metrics
  - the raster at each dock button's tile centre equals its destination candy, in Light and Dark, labelled and icon-only
  - dock buttons expose AXHelp
- `GameplayControlsViewTests`:
  - preset tests are replaced by readout tests ("100%" and "75% · 105 BPM" for the label "Speed")
  - the slider label changes to "Speed, 25 to 150 percent"
  - click button label and value "Off", a press toggles the metronome with the effective BPM, then "On", and AXHelp is present
  - the slider frame is identical at 100% and 75% speed
  - the 390pt containment test uses the new labels
- `GameplayControlsPresetLayoutTests`: deleted. The readout-stability test above replaces it.
- `GameplayHeaderViewTests`:
  - tempo tests move to `PracticeSettingsServiceTests` as `speedReadout` and `roundedBPMText` tests, keeping the NaN, infinity and fractional cases
  - the header at 75% has no "BPM at" and no "· BPM" label
  - the difficulty chip label is unchanged
- `PracticeSettingsServiceTests`: `formattedEffectiveBPM` tests deleted; presets test renamed for `speedTickMarks`.
- `ComponentRefactoringTests` and `GameplayViewTests`: expected label and string lists are updated ("SPEED", "50", "75", "125", "25", "150", "Speed presets", "Click off" out; "Speed", "Metronome click" in).
- Gallery screenshot suites keep writing Light and Dark PNGs for parity checks:
  - `ToyboxDesignSystemTests`, `ToyboxControlsTests`, `ToyboxActionsTests` and `ToyboxSongPiecesTests` write to `TOYBOX_ARTIFACT_DIR`, passed as `TEST_RUNNER_TOYBOX_ARTIFACT_DIR`.
  - `GameplayStateGalleryTests` writes to `VIRGO_SCREENSHOT_DIR`, passed as `TEST_RUNNER_VIRGO_SCREENSHOT_DIR`.
