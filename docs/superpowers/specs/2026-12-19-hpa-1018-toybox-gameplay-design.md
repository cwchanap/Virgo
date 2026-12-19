# HPA-1018 — Toybox gameplay: header, transport bar and notation that follows Light and Dark

2026-12-19 · Proposed · [HPA-1018](https://linear.app/cwchanap/issue/HPA-1018/ui-gameplay-header-transport-bar-and-notation-that-follows-light-and) · [Roadmap HPA-1012](https://linear.app/cwchanap/issue/HPA-1012/roadmap-toybox-ui-redesign-for-the-whole-app) · [Implementation plan](../plans/2026-12-19-hpa-1018-toybox-gameplay.md)

Baseline: main `47068aeb53fdd8cc9dc1396d8a8f589e6271733a` (foundations #71 and the app shell are merged). Design source: the ticket screenshot and its `toybox-06-gameplay.html` resource — the **Gameplay**, **Gameplay, dark mode** and **States: gameplay and results** boards at 1280 × 832. Inline styles in the HTML are the source for exact values.

## Goal and scope

Restyle the gameplay screen in Toybox and make it follow the Appearance setting (Light, Dark, System) instead of being forced dark. One PR.

In scope:

- Toybox header: back, drum ring, title/artist, difficulty chip in the song tint, tempo chip, Score / Accuracy / Timing tiles, grape combo sticker. The header's Play and Restart buttons are deleted.
- Sheet card with theme-driven notation colors, a pale grape wash on the current measure, an ink playhead, and a new judgment pop beside the playhead.
- Toybox transport bar: Restart / Play-Pause / Skip, elapsed + total time with a grape progress bar, labeled Speed value, 50/75/100/125 presets, 25–150 slider, Click toggle.
- Four states: chart loading, notation could not be prepared, MIDI missing or lost (inline pink bar, Resume when paused mid-song), background music unavailable (inline pink bar). Both modal `.alert`s go away.
- Update the "fixed-world Ink" rule in `CLAUDE.md`: gameplay leaves it, session results stays until HPA-1021.

Non-goals:

- Session results (HPA-1021 — keeps its own `.surface(.ink)` + `.colorScheme(.dark)`, so it is unaffected).
- Any change to `Packages/DrumNotation`, engraving, geometry or goldens. Scoring, timing windows, input handling, audio sync and data models are untouched.
- Measure numbers (the mockup shows them; the app does not engrave them today), bar lines in a separate tier (the package has two ink tiers), notation virtualization, animation polish, compact-width polish beyond keeping today's `ViewThatFits` fallback.
- No feature flag, no compatibility shim, no Engraved cleanup (HPA-1070).

## Architecture

### Theme flow

`GameplayView` drops `.surface(.ink)`, `.foregroundColor(Palette.chalk)` and `.colorScheme(.dark)` and applies `.toyboxSurface()`. Every chrome component already resolves `ToyboxTheme.resolve(colorScheme)` itself. Nothing on this screen references `Palette.*` afterwards.

Notation is the one place that must stay cheap. A new value type carries resolved colors as plain `Color`s:

```swift
struct GameplayNotationColors: Equatable {
    let ink: Color          // heads, stems, beams, bars, clef, meter, feel marks, warnings, playhead
    let staffLines: Color
    let measureWash: Color
    static let light = …    // ink #17131F, staffLines #8E879C, wash #B79CFF @ 0.34
    static let dark  = …    // ink #F7F3FF, staffLines #8177A0, wash #B79CFF @ 0.24
    static func resolve(_ scheme: ColorScheme) -> Self
    var drumNotationAppearance: DrumNotationAppearance { .init(foreground: ink, staffLines: staffLines) }
}
```

`GameplayView` reads `@Environment(\.colorScheme)` once in its body and passes `GameplayNotationColors` down. It replaces the static `GameplayView.notationAppearance`. `GameplayStaticNotationInput` gains a `colors` field, and **its `==` compares `generation && colors`** — today equality is generation-only, so without this a Light → Dark switch would not repaint the `.equatable()` sheet. The legacy fallback furniture (`StaffLinesBackgroundView`, `GameplayBarLinesView`, `GameplayClefsAndTimeSignaturesView`) and `GameplayFeelMarkView` / `GameplayRhythmWarningView` take the colors as parameters instead of `Palette.chalk`/`vermillion`. Rhythm warnings use `ink`: tomato means Miss and pink text on a white card is illegible. No drawing loop resolves a theme.

### Screen layout

`VStack(spacing: 16)` inside `padding(top: 20, horizontal: 28)`, matching the board:

| Region | Height | Notes |
|---|---|---|
| Header | 64 regular; intrinsic when compact | Always present, including loading |
| Alert bars | 0 or 60+ each | MIDI bar, then BGM bar, only when active |
| Sheet card | flexible | `toyboxSlab(fill: card, outline 3, radius 26, shadow 6)`, inner padding `14 + 3` top / `30 + 3` sides, content clipped to the card. The slab's `strokeBorder` draws inside the frame and takes no layout width, so the outline is added to the padding, as `ToyboxSegmentedControl` does. That makes the content box match the board's 1158pt. |
| Transport bar | 88 regular; intrinsic when stacked | radius 44 (28 when stacked), shadow 6, 26 bottom margin. Disabled until `isGameplayPrepared == true`, even when the view model already exists. |

Header, card and transport are mounted from the first frame. Only the card's content switches between loading and notation, so the first notes cannot cause a jump.

**Row width.** The sheet's row width is no longer the window width. One pure function owns the subtraction:

```swift
enum GameplaySheetMetrics {
    static func rowWidth(containerWidth: CGFloat) -> CGFloat  // w − 2·28 − 2·(30 + 3); 1280 → 1158 (the board's SVG width)
}
```

`prepareGameplay(initialRowWidth:)` seeds the view model with it before `setupGameplay()`. The "first layout knows its row width" rule is preserved.

**The card stays outside the shared scroll content.** `sheetMusicView(geometry:)` stays the bare scroll content in sheet coordinates. The root places it inside the card's padding behind its own `GeometryReader`, so the proxy it receives (and its existing `onAppear` / `onChange(of: geometry.size.width)` → `updateRowWidth`) is the actual inner width. Because that padding includes the outline, the inner width is the same 1158pt as the seed, so no relayout follows opening a chart.

The raster and geometry probes keep hosting `sheetMusicView` directly at their pinned 1024pt. Their engraving rects, clipping masks and row width are therefore unchanged: no 33/17pt card offset and no re-engrave at 902pt. The inset is tested once at the root.

### Header (`Virgo/components/GameplayHeaderView.swift`, rewritten in place)

Inputs: `track`, `viewModel: GameplayViewModel?`, `practiceSettings` (observed for the tempo chip), `onDismiss`. The view model stays optional, as today. On frame 1 it is `nil`, so the header falls back to `LiveScoreSnapshot.empty` and reads title, artist, BPM, difficulty, level and tint from `track.chart`. `track` is already `viewModel?.track ?? cachedFallbackTrack`. The header therefore renders the same before and after preparation. The `isPlaying`, `onPlayPause` and `onRestart` parameters and the `gameplayHeader*` identifiers are deleted.

- Back: `ToyboxRoundIconButton` 52pt, chevron, id `gameplayBackButton` kept.
- `ToyboxDrumRing(bpm:, tint:, size:)` at the existing size that renders 56pt. Tint is `ToyboxSongTint.candy(for: chart.song?.serverSongId)`.
- Title Rubik 900 28, single line. Artist 14 muted. Difficulty chip `ToyboxChip("\(difficulty.rawValue) \(chart.level)", style: .candy(tint))`. Tempo chip: see below.
- Tiles: `ToyboxStatTile` Score (grouped digits, min 124), Accuracy (min 92), Timing (min 92). "QLTY" becomes **Timing** and keeps the `timingQualityPercentText` value.
- Combo: `ToyboxSticker.combo(count:isBroken:)` with `isBroken = currentCombo == 0 && missCount > 0`. The sticker is always visible, so a combo break stays readable until the combo rebuilds. The existing milestone scale effect and `showComboBreakFeedback` haptic/timing stay as they are.
- The tempo chip needs a white/dark-card fill, which `ToyboxChip` does not offer (`.neutral` is `#E4DBFB`). Add one case, `ToyboxChipStyle.card`, to the shared chip.
- Tempo text is a pure static function `GameplayHeaderView.tempoText(baseBPM:speed:)`: `"140 BPM"` at 1.0×, `"105 BPM at 75%"` otherwise.
- Keep the `ViewThatFits` regular/compact pair. Compact stacks rows with intrinsic height:
  - back, ring, and title/artist;
  - the difficulty and tempo chips;
  - the tiles, with the sticker beside them if it fits (`ViewThatFits`) or on its own row below.

  At the 390pt split-view width (334pt after margins), the three tiles take 328pt, so the sticker wraps. Combo break must stay visible there.
- The header stays the only view that reads `liveScoreSnapshot`. `GameplayView.body` still never reads score state.

### Sheet card, wash, playhead, judgment pop

Layer order inside the scroll content, which is the card's child and not the card itself: **wash leaf → static notation (`.equatable()`) → playhead + pop leaf → row anchors**.

- A pure helper, `GameplayPlayheadBand.rect(engraving:measuresByIndex:measureIndex:) -> CGRect?`, returns the current measure's x-range (`xOffset`, `width`) and a vertical band of the measure's row `paintedBounds` padded 8pt. The legacy fallback (no engraving) gets `nil`.
- **Observation boundary.** Both leaves take `viewModel` and read its playback state inside their own `body`. `sheetMusicView(geometry:)` reads none of `purpleBarPosition`, `currentMeasureIndex` or `latestJudgment`. Today it reads `purpleBarPosition` to build `GameplayPlayheadBarView(position:)`, which re-evaluates `GameplayView.body` on every playhead move. This change removes that too.
- The **wash leaf** reads `viewModel.currentMeasureIndex` and the band. It draws `RoundedRectangle(cornerRadius: 16)` in `colors.measureWash`, only while the playhead is showing.
- The **playhead leaf** reads `purpleBarPosition` (unchanged semantics; `DrumTabPlayheadAlignmentTests` still apply). It draws a value view, `GameplayPlayheadMark(position:band:colors:)`: a 5pt round-capped opaque `ink` line spanning the band (legacy fallback: `staffHeight`, as today) and a 9pt-radius dot on top. This replaces the vermillion beat column. Tests can tell the opaque mark apart from the translucent wash.
- **Judgment pop**: a private view in the playhead file. A 28pt pill, radius 14, Rubik 900 14, `accuracy.toyboxColor` fill, `textOnCandy` text, label from `accuracy.toyboxLabel`, id `gameplayJudgment`. It sits 17pt right of the playhead, clamped inside the content width. It is local to gameplay because `ToyboxJudgmentBadge` is the 44pt results-sized badge.
- **Design correction — judgment pop vertical placement (final review).** The mockup keeps the pill above the row's ink: in `toybox-06-gameplay.html` the pill is at SVG y 0–28 while the wash starts at y 16 and the highest notation ink sits around y 48. The earlier "at the band top" wording let the pill hang 28pt down over the top staff line and cover upcoming hi-hat noteheads (and beamed stems) during continuous eighth-note passages. The pill now uses `EngravedNotation` row geometry to stay clear of every ink rect (noteheads, rests, stems, beams, flags, ledgers, dots, articulations, controls, tuplets, and staff furniture) whose horizontal span overlaps the pill: it prefers the space above the row's ink, drops below the row's ink when the sheet top leaves no room above, and is clamped to the sheet bounds (top ≥ 0, inside `contentHeight`). The legacy no-engraving fallback sits just above the staff top. Horizontal placement (17pt right of the playhead, clamped inside `contentWidth`), 28pt height, id `gameplayJudgment`, `accuracy.toyboxLabel`, and colors are unchanged.

**View model (judgment batching).** In `GameplayViewModel` and `+Computations`:

- `@ObservationIgnored var pendingJudgment: TimingAccuracy?` is written by `recordHit` (any accuracy) and by both miss scans when they process a miss. Writing it notifies nobody.
- `private(set) var latestJudgment: TimingAccuracy?` (observed) and `@ObservationIgnored private var latestJudgmentShownAt: Double`.
- A `private(set)` setter is not visible from the other extension files, so every mutation lives in `GameplayViewModel.swift`, following the `installPreparedNotation` pattern. That file adds `publishPendingJudgment(elapsedTime:)` (publish or expire) and `clearJudgment()`. `+VisualUpdates` and `+Computations` only call these methods and write the internal `pendingJudgment`.
- The shared `updateContinuousVisuals(elapsedTime:track:)` (30 Hz tick + metronome callback) calls `publishPendingJudgment(elapsedTime:)` once per tick, **at the end** of the method. Both the timeline and legacy branches run `scanForMissedNotes` inside that call, so an auto-miss found on a tick is published on the same tick.
- It clears `latestJudgment` when `elapsedTime - shownAt > 0.8` **or** `elapsedTime < shownAt`. Elapsed time can step backward, for example when a speed change rescales it, and the second condition stops a stale judgment from staying on screen.
- `resetScoring()` calls `clearJudgment()`, which clears all three.

Only the playhead leaf reads `latestJudgment`. A burst of hits costs at most one leaf invalidation per tick, and the sheet and `GameplayView.body` never observe hits.

### Transport bar (`Virgo/components/GameplayControlsView.swift`, rewritten in place)

The signature is unchanged except that it now also works before the view model exists (bindings constant), so the bar renders in the loading state.

The whole bar, including Click, presets and slider, is `.disabled(!isGameplayReady)` (`isGameplayPrepared == true`). `prepareGameplay` assigns `viewModel` *before* `loadChartData()` / `setupGameplay()`, so a non-nil view model does not mean the bar is ready.

Width: `ViewThatFits(in: .horizontal)` over two layouts:
- **Regular:** one 88pt row.
- **Stacked:** three rows of intrinsic height, radius 28.
  - transport buttons, then time and progress;
  - Speed value, then presets;
  - slider with its end values, then Click.

At 334pt the buttons alone take 168pt and the presets at least 176pt, so the one-row bar cannot fit there.

- `ToyboxRoundIconButton` Restart 52 / Play-Pause 64 prominent / Skip 52. Ids `gameplayMainRestartButton`, `gameplayMainPlayPauseButton` and `gameplaySkipToEndButton` are kept. Labels and hints are as today.
- Elapsed (Rubik 800 16, monospaced digits) · `ToyboxProgressBar(value:label: "Song progress")` · total (muted). The combined "Playback progress" accessibility element is kept.
- Speed: a "SPEED" caption above the `formattedSpeed` value (Rubik 900 17).
- Presets: `ToyboxSegmentedControl` over integer percents `[50, 75, 100, 125]`. Its binding is `Int((speed * 100).rounded())`. A slider value that matches no preset highlights none.
- Slider: `ToyboxSlider(range: 0.25...1.5, step: 0.05, label: "Fine speed, 25 to 150 percent", valueText: { "\(Int(($0 * 100).rounded()))%" })`, 96pt wide, with the end values "25" and "150". The default value text would read "0.75". It routes through the existing `onSpeedChange`, whose debounce is untouched.
- Click: `ToyboxToggle(onLabel: "Click on", offLabel: "Click off", systemImage: "metronome", isOn:)`. Its binding reads `metronome.isEnabled` and calls the existing `metronome.toggle(bpm: effectiveBPM, timeSignature:)`.

### States

| State | Trigger (unchanged source) | Presentation |
|---|---|---|
| Chart loading | `!isGameplayReady` | Header + disabled transport. The card shows "Getting the chart ready…" (Rubik 800 19) over a local static `GameplayLoadingBar`, id `gameplayLoadingCard`. The bar is 260 × 18 with a 2.5 outline and a grape segment at 22–60%. Its accessibility label is "Loading chart", with no value. `ToyboxProgressBar` stays determinate-only, because it would read out a fake percentage. "Loading..." text is gone. |
| Notation could not be prepared | `fatalPracticeMessage != nil` | Full-screen ground with a centered `ToyboxEmptyStateCard(title: "This chart can't be shown", message: <reason>, systemImage: "exclamationmark.triangle", actionLabel: "Back to songs", .primary)`. Ids are kept: the card container (`.contain`) carries `rhythmFatalPracticeMessage`, and the action carries `rhythmFatalBackButton` through a new defaulted `ToyboxEmptyStateCard(actionAccessibilityIdentifier: String? = nil)`. Without `onDismiss` there is no action (current test contract). |
| MIDI missing / lost | `isShowingMIDIDeviceAlert` + `midiDeviceAlertMessage` | `ToyboxAlertBar` above the card, id `gameplayMIDIAlertBar`. The title is "MIDI kit disconnected." when the run was paused by a disconnect, otherwise "MIDI device needed.". The message is today's string. A new `midiAlertOffersResume: Bool` adds a **Resume** action that calls `togglePlayback()`. It is set only by `handleSelectedMIDISourceDisconnect()` when it paused playback, which marks an interrupted run. It **survives** a refused retry: the start gate re-shows the bar but does not touch the flag. It is cleared only on a successful start (where `startPlayback()` already clears the alert), on restart (`resetPlaybackState()`), and on cleanup. A fresh blocked start therefore never offers Resume, and an interrupted run keeps Resume until it actually resumes or restarts. |
| Background music unavailable | `bgmLoadingError != nil` | `ToyboxAlertBar(title: "Background music unavailable.", message: "<error> Playing with the metronome only.", actionLabel: "Dismiss")`, id `gameplayBGMAlertBar`. Dismiss sets `bgmLoadingError = nil`. |

### File map

| File | Change |
|---|---|
| `Virgo/views/GameplayView.swift` | Toybox root, persistent layout, alert bars, loading card + private `GameplayLoadingBar`, fatal card, colors, row-width seed. Remove `.alert`s, forced dark, `Palette` use. `StaffLinesBackgroundView` takes a color. |
| `Virgo/views/subviews/GameplaySheetMusicView.swift` | Card chrome, `GameplayStaticNotationInput.colors` + equality, colored fallback furniture, new layer order, `GameplaySheetMetrics`. |
| `Virgo/views/subviews/GameplayPlayheadLayer.swift` (new) | `GameplayNotationColors`, `GameplayPlayheadBand`, wash leaf, playhead + judgment pop leaf. |
| `Virgo/views/subviews/GameplayPlaybackControls.swift` | Pass through to the new bar; the bar is disabled until gameplay is prepared. |
| `Virgo/components/GameplayHeaderView.swift` | Rewritten (see Header). |
| `Virgo/components/GameplayControlsView.swift` | Rewritten (see Transport bar). |
| `Virgo/views/GameplayNotationAnnotationViews.swift` | Feel/warning views take `ink`. |
| `Virgo/components/Toybox/ToyboxFeedback.swift` | Add `ToyboxChipStyle.card` and the defaulted `ToyboxEmptyStateCard.actionAccessibilityIdentifier`. |
| `Virgo/viewmodels/GameplayViewModel.swift`, `+Computations`, `+VisualUpdates`, `+Playback` | Judgment properties and their publish/clear methods (declaring file only), the call sites, and the `midiAlertOffersResume` lifecycle. |
| `CLAUDE.md` | Gameplay leaves the fixed-world Ink rule, and notation colors are plain values. |

### Trade-offs

- **Two notation ink tiers, not three.** The mockup's bar lines are `#5E566E`. The package paints bars in `foreground`, and the ticket forbids package changes, so bars render in ink. This is a deliberate, visible deviation for parity review.
- **The sticker's break state is derived, not timed.** `combo == 0 && missCount > 0` needs no new state and matches "0× combo break" staying visible until the next good hit.
- **Judgment via tick batching rather than a per-hit `Task` hide timer.** This reuses the existing 30 Hz path, adds no timers, and is testable through `updateContinuousVisualsForTesting`.
- **MIDI keeps its two properties plus one flag** instead of a new enum. `GameplayMIDIDisconnectTests` (13 references) stays valid.

## Test impact

- Goldens: unchanged. `VirgoTests/Goldens/` must have an empty diff.
- Pixel-differential sheet suites (`GameplaySheetMusicMountingTests`, `GameplaySheetMusicSmokeTests`, `DrumTabRenderProbeTests`) are color-agnostic, and still host `sheetMusicView` without the card, at 1024pt. Parameterize the mounting and smoke differentials over `[.light, .dark]` via `rasterizeHostedView(..., colorScheme:)`.
- The smoke playhead probe now sees wash + mark. It requires every changed pixel to lie in `washRect ∪ markRect`, and the mark's center column inside the band to rasterize as opaque `ink`, which the translucent wash alone cannot produce.
- `SwiftUIRenderingNotationTests` changes `GameplayView.notationAppearance` to `GameplayNotationColors.dark.drumNotationAppearance`.
- `SwiftUIRenderingSettingsAndHeaderTests` header tests: "Timing" instead of "QLTY", no header transport ids, tempo chip text.
- At 390pt, use `hostedAccessibilityFramesAndWindow` to check that every header and transport control, and Combo break, is inside the viewport and reachable.
- `ComponentRefactoringTests` controls tests: new bar ids and labels.
- `GameplayViewTests`: the "Loading..." assertion becomes "Getting the chart ready…" plus the `gameplayLoadingCard` id. The main play id is present but disabled, and there is no header id.
- `rhythmFatalSheetRendersMessageOnlyWithoutOnDismiss` asserts "This chart can't be shown" instead of "Practice unavailable", and the absence of "Back to songs".
- UI tests: `UITestHelpers` / `GameplayViewUITests` drop the `gameplayHeader*` candidates. `requireGameplayPlayPauseControl` waits for the main Play button to be **enabled and hittable**, because the persistent chrome exists while loading. `GameplayBGMFailureUITests` finds `gameplayBGMAlertBar` and taps Dismiss instead of the alert's OK.
