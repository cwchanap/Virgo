# HPA-1018 — Toybox gameplay: implementation plan

2026-12-19 · [Linear HPA-1018](https://linear.app/cwchanap/issue/HPA-1018/ui-gameplay-header-transport-bar-and-notation-that-follows-light-and) · [Design spec](../specs/2026-12-19-hpa-1018-toybox-gameplay-design.md) · Base main `47068aeb53fdd8cc9dc1396d8a8f589e6271733a`

One PR on `jack65786656/hpa-1018-ui-gameplay-header-transport-bar-and`. These are the implementation steps. The spec owns the design values.

Hard constraints for every step:

- No edits under `Packages/DrumNotation/` or `VirgoTests/Goldens/`.
- No changes to scoring, timing windows, input matching, audio scheduling, SwiftData models, `VirgoApp.swift` or `SessionResultsView.swift`.
- Change callers and their tests in the same commit.
- Run tests serially with `-parallel-testing-enabled NO`, and never run two `xcodebuild` jobs against one derived-data path.

Known issue: the full `VirgoTests` run has a pre-existing flaky SwiftData crash on main (`\Chart.difficulty` detached). Record the baseline in Step 0 so it is not mistaken for a regression.

## Step 0 — Baseline

- [ ] Branch from main. Run the macOS unit suite once on the untouched branch and save the failing-test list (if any) to the PR description as the baseline.
- [ ] Keep the extracted mockup boards (Linear image + `toybox-06-gameplay.html`) in the session scratchpad for parity checks. Do not commit them.

## Step 1 — Notation colors as plain values

- [ ] Create `Virgo/views/subviews/GameplayPlayheadLayer.swift` with `GameplayNotationColors` (`light`, `dark`, `resolve(_:)`, `drumNotationAppearance`), using the hex values in the spec.
- [ ] In `GameplaySheetMusicView.swift`:
  - Add `let colors: GameplayNotationColors` to `GameplayStaticNotationInput`.
  - Make both `GameplayStaticNotationInput.==` and `GameplayStaticNotationView.==` compare `generation` **and** `colors`.
  - Thread `colors` into `DrumNotationView(appearance:)`, `GameplayBarLinesView`, `GameplayClefsAndTimeSignaturesView` and `StaffLinesBackgroundView` (in `GameplayView.swift`).
  - Delete `GameplayView.notationAppearance`.
  - `staticNotationInput(viewModel:)` takes the colors.
- [ ] `GameplayNotationAnnotationViews.swift`: `GameplayFeelMarkView` and `GameplayRhythmWarningView` take an `ink: Color`. Pass it from `GameplayNotationAnnotationOverlay`.
- [ ] Tests, in the same commit:
  - `SwiftUIRenderingNotationTests` uses `GameplayNotationColors.dark.drumNotationAppearance`.
  - New `GameplayNotationColorsTests` asserts both palettes' hex values. It also asserts that two inputs with the same generation but different colors are **not** equal, and that equal generation + colors are equal.
  - Parameterize `GameplaySheetMusicMountingTests.sheetMusicViewMountsNoteHeadLayer` and the `GameplaySheetMusicSmokeTests` differentials with `arguments: [ColorScheme.light, .dark]` via `rasterizeHostedView(..., colorScheme:)`.

## Step 2 — Sheet card, row width, wash and playhead

- [ ] Add `GameplaySheetMetrics.rowWidth(containerWidth:)` and use it for the `prepareGameplay(initialRowWidth:)` seed. Test: `rowWidth(containerWidth: 1280) == 1158`. **Do not** change the `updateRowWidth(geometry.size.width)` call sites in `sheetMusicView`: they already receive the actual inner width, because the root hosts `sheetMusicView` behind a `GeometryReader` placed inside the card padding.
- [ ] Build the card at the **root** (in `GameplayView`), not inside `sheetMusicView`. `sheetMusicView(geometry:)` stays the bare scroll content in sheet coordinates, so every probe that hosts it directly keeps its pinned 1024pt width, engraving rects and clipping masks.
  - Use `.toyboxSlab` with fill `theme.card`, outline 3, radius 26 and shadow 6.
  - Set the inner padding to top `14 + ToyboxMetrics.outlineWidth`, sides `30 + ToyboxMetrics.outlineWidth` and bottom 0, because `strokeBorder` takes no layout width. Clip to the card shape.
  - Inside the padding: `GeometryReader { inner in sheetMusicView(geometry: inner) }`.
  - Replace the scroll `.background(Palette.stage)` with `.background(theme.card)`. Add accessibility id `gameplaySheetCard` on the card container.
  - Root-level hosted test: mount the full `GameplayView` with a prepared view model at 1280 × 832 and assert `viewModel.cachedLayoutRowWidth == 1158`. Tests take the synchronous `updateRowWidth` path, so this also proves the inner reader agrees with the seed.
- [ ] Add `GameplayPlayheadBand.rect(engraving:measuresByIndex:measureIndex:)` to the new file. Unit test it against a fixture engraving: the x-range equals the measure's `xOffset`/`width`, the vertical band contains the row's `paintedBounds`, and the result is `nil` for a missing measure.
- [ ] Add the wash leaf (`RoundedRectangle(cornerRadius: 16)`, `colors.measureWash`) **below** `GameplayStaticNotationView`. It reads `currentMeasureIndex` and is shown only when `purpleBarPosition != nil`. Replace `GameplayPlayheadBarView(position:)` with a leaf that takes `viewModel` and renders a value view `GameplayPlayheadMark(position:band:colors:)`: an opaque 5pt round-capped ink line spanning the band (legacy: `staffHeight`) and a 9pt-radius top dot.
- [ ] Both leaves take `viewModel` and read `purpleBarPosition`, `currentMeasureIndex` and later `latestJudgment` in their own `body`. After this step, `sheetMusicView(geometry:)` must not read any of the three. Check with a grep in review.
- [ ] `GameplaySheetMusicGeometrySmokeTests`, `GameplaySheetMusicRowAnchorTests`, `GameplaySheetMusicClippingProbe` and `DrumTabPlayheadAlignmentTests` stay green **unchanged**, because the card is outside the content they host.
- [ ] Update the `GameplaySheetMusicSmokeTests` playhead probe (the old beat-column band), since idle → playing now adds the wash as well as the mark:
  - (a) Every changed pixel lies inside `washRect ∪ markRect`.
  - (b) Pixels on the mark's center column inside the band rasterize as opaque `ink` (within antialias tolerance). The translucent wash alone cannot produce that, so it cannot satisfy the check.

## Step 3 — Judgment batching and pop

- [ ] `GameplayViewModel.swift`: add `@ObservationIgnored var pendingJudgment: TimingAccuracy?` (internal, so `+Computations` can write it), `private(set) var latestJudgment: TimingAccuracy?` and `@ObservationIgnored private var latestJudgmentShownAt: Double = 0`.
- [ ] Swift hides a `private(set)` setter from other files, so add the only mutators **in this same file**, next to `installPreparedNotation`:
  - `func publishPendingJudgment(elapsedTime: Double)`: publish pending → latest with `shownAt = elapsedTime` and clear pending. Otherwise, set latest to nil when `elapsedTime - shownAt > 0.8 || elapsedTime < shownAt`.
  - `func clearJudgment()`: clears all three.
- [ ] `+Computations`: set `pendingJudgment = result.timingAccuracy` in `recordHit` after the duplicate guard, and `pendingJudgment = .miss` in both `scanForMissedNotes` loops when a miss is processed. `resetScoring()` calls `clearJudgment()`.
- [ ] `+VisualUpdates`: call `publishPendingJudgment(elapsedTime:)` at the **end** of `updateContinuousVisuals(elapsedTime:track:)`, after whichever branch ran (both call `scanForMissedNotes` internally). Restructure the early `return` in the timeline branch so the call always runs.
- [ ] Add the pop to the playhead leaf: a 28pt pill with `toyboxColor`, `toyboxLabel` and `textOnCandy`, 17pt right of the playhead, vertically clear of the row's ink (above it when there is room, otherwise below it; see the spec's design correction) and clamped inside the sheet bounds, id `gameplayJudgment`.
- [ ] New `GameplayJudgmentBatchingTests`, driven by `GameplayViewModelTestSupport` and `updateContinuousVisualsForTesting`:
  - (a) `recordHit` leaves `latestJudgment` nil until a tick.
  - (b) One tick publishes the most recent of several pending hits.
  - (c) An auto-miss found by the miss scan of a tick is published as `.miss` on **that same** tick.
  - (d) The judgment clears after 0.8 s of song time.
  - (e) `resetScoring` clears it.
  - (f) 100 hits leave `notationLayoutGeneration` and `staticNotationInput(...)` equality unchanged. This is the automated stand-in for the "no new dropped frames" check: the sheet never invalidates on hits.
  - (g) A tick with `elapsedTime` earlier than `shownAt` (rewind) clears the judgment.

## Step 4 — Header

- [ ] Add `case card` to `ToyboxChipStyle` (fill `theme.card`, text `theme.ink`). Extend the existing chip rendering test.
- [ ] Rewrite `GameplayHeaderView` per the spec:
  - Delete `isPlaying`, `onPlayPause`, `onRestart` and the `gameplayHeader*` buttons. Add `practiceSettings`. Keep `viewModel: GameplayViewModel?` optional: `nil` gives `LiveScoreSnapshot.empty`, and all chart metadata comes from `track.chart`.
  - Add `static func tempoText(baseBPM:speed:)`.
  - Use `ToyboxSticker.combo(count:isBroken: combo == 0 && missCount > 0)`.
  - Tiles are labeled Score / Accuracy / Timing. Keep the `ViewThatFits` compact fallback, with stacked rows of intrinsic height:
    - back, ring, and title/artist;
    - chips;
    - tiles, with the sticker beside them if it fits or on its own row below.
  - Update the call site in `GameplayView`.
- [ ] Tests:
  - `SwiftUIRenderingSettingsAndHeaderTests`'s three header tests assert "Timing" (not "QLTY"), the tempo chip text, and that no `gameplayHeaderPlayPauseButton` / `gameplayHeaderRestartButton` exists.
  - Extend the 390pt compact test with `hostedAccessibilityFramesAndWindow`: every header element, including the sticker in its Combo break state, has a frame inside the viewport.
  - Add `tempoText` cases: `(140, 1.0) → "140 BPM"`, `(140, 0.75) → "105 BPM at 75%"`.
  - Combo-break derivation: combo 0 with no misses is not broken; combo 0 after a miss is broken.
  - With `viewModel: nil`, the header renders the title, difficulty chip, tempo chip and tiles, and the score tile reads 0.

## Step 5 — Transport bar

- [ ] Rewrite `GameplayControlsView` per the spec. It keeps the `gameplayMain*` and `gameplaySkipToEndButton` ids, uses the integer-percent preset binding (derived from `PracticeSettingsService.speedPresets`), `ToyboxSlider` (step 0.05, `valueText` → `"75%"`) and the `ToyboxToggle` Click control. `onSpeedChange` and its debounce stay untouched.
- [ ] The bar uses `ViewThatFits(in: .horizontal)` over two layouts:
  - the regular 88pt single row;
  - a stacked fallback of intrinsic height with three rows: transport + time/progress, Speed + presets, slider + Click.
- [ ] `GameplayPlaybackControls.swift`: the whole bar is `.disabled(!isGameplayReady)`, i.e. disabled until `viewModel?.isGameplayPrepared == true`, including when the view model exists but is still loading. Before the view model exists, render it with constant bindings, `GameplayView.metronome` and the environment `practiceSettings`.
- [ ] Tests:
  - Update `ComponentRefactoringTests` controls tests for the new ids and labels.
  - Add a case where the speed is 0.80, so no preset is selected, and one where the speed is 0.75, so "75" is selected.
  - Add a Click toggle test: the binding reads `metronome.isEnabled`.
  - The slider's accessibility value reads "75%" at 0.75, not "0.75".
  - At 390pt, use `hostedAccessibilityFramesAndWindow`: Restart, Play, Skip, all four presets, the slider and Click are inside the viewport and none overlap. This proves the stacked layout is in use.

## Step 6 — Root layout and states

- [ ] `GameplayView.body`:
  - Remove `.surface(.ink)`, `.foregroundColor(Palette.chalk)` and `.colorScheme(.dark)`. Apply `.toyboxSurface()`.
  - Read `@Environment(\.colorScheme)` once to build `GameplayNotationColors`.
  - Always mount header → alert bars → card → transport. The card content is either the loading card (`gameplayLoadingCard`, "Getting the chart ready…", private static `GameplayLoadingBar`; `ToyboxProgressBar` is not used, and stays determinate-only) or the notation.
  - Keep `.task(id:)` and the row-width seed.
  - Keep `gameplayRoot` on the container.
- [ ] Add a defaulted `actionAccessibilityIdentifier: String? = nil` to `ToyboxEmptyStateCard`, applied to the action button. Extend the existing empty-state card test so the identifier is present when set and absent by default.
- [ ] Replace `rhythmFatalSheet` with the `ToyboxEmptyStateCard` presentation, keeping its signature. The card container (`.accessibilityElement(children: .contain)`) carries `rhythmFatalPracticeMessage`, and the action carries `rhythmFatalBackButton`. Update `GameplayViewTests.rhythmFatalSheetRendersMessageOnlyWithoutOnDismiss` to assert "This chart can't be shown" plus the message, and that "Back to songs" is absent.
- [ ] Delete both `.alert` modifiers and add the alert bars:
  - `gameplayMIDIAlertBar`: Resume when `midiAlertOffersResume`.
  - `gameplayBGMAlertBar`: Dismiss clears `bgmLoadingError`.
- [ ] In `+Playback`:
  - Add `midiAlertOffersResume`. Set it to true only in the `isPlaying` branch of `handleSelectedMIDISourceDisconnect()`.
  - The start-gate branches (no source selected / source unavailable) **do not touch it**, so an interrupted run keeps Resume through a refused retry.
  - Clear it only where a run really (re)starts or ends: where `startPlayback()` already clears the alert (successful start), in `resetPlaybackState()` (restart and completion), and in `cleanup()`.
- [ ] If `GameplayView.swift` exceeds SwiftLint's type-body limit, move the loading card and alert bars into `Virgo/views/subviews/GameplayStateViews.swift`.
- [ ] Unit tests:
  - `GameplayViewTests`: the existing non-nil-but-unprepared fixture (`vm` without `setupGameplay()`) shows "Getting the chart ready…" and `gameplayLoadingCard`. `gameplayMainPlayPauseButton`, presets, slider and Click all exist but are **disabled**. No `gameplayHeaderPlayPauseButton`.
  - `GameplayMIDIDisconnectTests`, using the gated input manager from `testSelectedSourceDisconnectAutoPausesGameplay`:
    - (a) A disconnect while playing sets `midiAlertOffersResume`.
    - (b) Then `selectedSourceAvailable = false`; `togglePlayback()` is refused, and the alert and `midiAlertOffersResume` are both still true.
    - (c) Then `selectedSourceAvailable = true`; `togglePlayback()` resumes and clears both.
    - (d) Disconnect while playing, then `restartPlayback()`: the flag is cleared.
    - (e) A fresh blocked start, with no prior run, shows the alert with `midiAlertOffersResume == false`.
  - Update the comment in `GameplayViewModelBGMTimelineTests` that names the modal alert.
- [ ] UI tests:
  - `UITestHelpers.requireGameplayPlayPauseControl` / `requireGameplayRestartControl` and `GameplayViewUITests` drop the `gameplayHeader*` candidates.
  - `requireGameplayPlayPauseControl` (and so `openGameplay`) waits until `gameplayMainPlayPauseButton` is **enabled and hittable**. The chrome now exists during loading, so a bare existence check would pass before the chart is ready.
  - `GameplayBGMFailureUITests` waits for `gameplayBGMAlertBar` containing "Background music unavailable.", "UI test injected failure" and "Playing with the metronome only.", taps **Dismiss**, and asserts the bar is gone. Keep the dock/shell-absence assertions.

## Step 7 — Hosted state gallery (screenshot + accessibility gate)

- [ ] Add `VirgoTests/GameplayStateGalleryTests.swift` (`@Suite(.serialized) @MainActor`, macOS). For `ColorScheme` × {playing, loading, notation failed, MIDI lost mid-song, BGM unavailable, combo break}, mount the real `GameplayView` at 1280 × 832 with `.environment(\.colorScheme, scheme)` applied to the **hosted content**, not only to the PNG raster. Use injected view models via `GameplayViewModelTestSupport`.
  - **Playing:** set `isPlaying`, then call `recordHit` with a `NoteMatchResult` matched to the **first** rhythm target at `.perfect`. Advance one tick with `updateContinuousVisualsForTesting(elapsedTime:)` at that target's time, before the next target's late window expires. Require a `gameplayJudgment` labelled "Perfect" and combo 1. An auto-miss cannot satisfy this.
  - **Loading:** use the real readiness path: a view model that has not run `setupGameplay()`.
  - **Notation failed:** `installPreparedNotation(.failed(…))`.
  - **MIDI lost:** inject the gated input manager (`requiresMIDISourceForGameplay: true`, source available), call `startPlayback()`, *then* `handleSelectedMIDISourceDisconnect()`. Otherwise the handler returns early or shows the pre-start copy. Require "MIDI kit disconnected." and a Resume action.
  - **BGM unavailable:** set `bgmLoadingError`.
  - **Combo break:** auto-miss via the miss scan, then a tick.
  - Assert each state's identifiers **and frames** with `hostedAccessibilityFramesAndWindow(of:viewport:)`. `hostedAccessibilityLabels` returns labels only. Every expected element must have a frame inside the window.
  - When `ProcessInfo.processInfo.environment["VIRGO_SCREENSHOT_DIR"]` is set (passed as `TEST_RUNNER_VIRGO_SCREENSHOT_DIR`), also write `gameplay-<state>-<light|dark>.png` with `rasterizeHostedView(..., colorScheme:, outputURL:)`. Never commit the PNGs.
- [ ] Layout-jump gate in the same suite: rasterize loading and ready in Light at 1280 × 832, then assert the card outline's top and bottom edge rows (sampled at x = 640) sit at identical y in both rasters.

## Step 8 — Guidance

- [ ] `CLAUDE.md`:
  - The fixed-world Ink bullet now lists **session results only**.
  - Add one line under the Toybox section: gameplay follows Appearance, and notation colors are resolved once into `GameplayNotationColors`, passed as plain values, and part of `GameplayStaticNotationInput` equality.
  - Remove gameplay from the "Fixed-world Ink screens (gameplay, session results)" wording.

## Verification commands

```sh
swiftlint lint
xcodebuild test -project Virgo.xcodeproj -scheme Virgo -destination 'platform=macOS' -configuration Debug \
  -only-testing:VirgoTests -parallel-testing-enabled NO ONLY_ACTIVE_ARCH=NO CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO -derivedDataPath ./DerivedData
xcodebuild test -project Virgo.xcodeproj -scheme Virgo -destination 'platform=macOS' \
  -only-testing:VirgoUITests -parallel-testing-enabled NO -derivedDataPath ./DerivedData
swift test --package-path Packages/DrumNotation
git diff --exit-code main -- VirgoTests/Goldens Packages/DrumNotation
git diff --check
```

## E2E acceptance criteria (agent-executed)

The visual parity checks run live on one platform (iPad simulator) through **XcodeBuildMCP**. The change is shared SwiftUI with no platform-specific code, so one platform suffices. The macOS suites above are the ticket's required test gate. XcodeBuildMCP's macOS workflow is not enabled in this environment, so they run via the `xcodebuild` fallback that `CLAUDE.md` documents. The agent judges each screenshot against the mockup board with the listed criteria. There are no human checks.

### A. Automated gates (all must pass)

1. `swiftlint lint` reports no new errors.
2. `VirgoTests` on macOS is green, apart from the Step 0 baseline flakes. This includes `GameplayNotationColorsTests`, `GameplayJudgmentBatchingTests`, `GameplayStateGalleryTests`, `GameplayMIDIDisconnectTests`, the 390pt header/transport containment tests, the Light/Dark-parameterized sheet raster suites, `DrumTabGoldenTests` and `DrumTabPlayheadAlignmentTests`.
3. `VirgoUITests` on macOS is green, including `GameplayViewUITests` and `GameplayBGMFailureUITests`.
4. `git diff --exit-code main -- VirgoTests/Goldens Packages/DrumNotation` exits 0, so goldens and the package are untouched.
5. iPad simulator build succeeds: XcodeBuildMCP `build_sim`.

### B. Live gameplay, Light (XcodeBuildMCP, iPad simulator)

1. `session_show_defaults`. If unset, `session_set_defaults` with `projectPath: Virgo.xcodeproj`, `scheme: Virgo`, and an installed **iPad** simulator (e.g. `iPad Pro 11-inch (M4)`; never an iPhone).
2. `build_run_sim` with `launchArgs: ["-UITesting", "-ResetState", "-appearanceMode", "light"]`.
3. Navigate with `snapshot_ui` + `tap` / `type_text`: Start → Songs → search "Thunder Beat" → expand the row → Easy. Then `snapshot_ui` must show:
   - `gameplayRoot`, `gameplayBackButton`, "Thunder Beat", "Rock Masters", an "Easy <level>" chip and a "<bpm> BPM" chip.
   - "Score", "Accuracy" and "Timing" tiles, and a combo sticker.
   - `gameplaySheetCard`, `gameplayMainRestartButton`, `gameplayMainPlayPauseButton`, `gameplaySkipToEndButton`.
   - Presets 50/75/100/125 with 100 selected, the speed slider, and the Click toggle.
   - It must **not** contain `gameplayHeaderPlayPauseButton` or `gameplayHeaderRestartButton`, and must not contain "QLTY".
4. `screenshot`, compared to the **Gameplay** board:
   - Lavender ground (`#EFE9FF`).
   - White sheet card with a 3pt ink outline and a hard bottom-right shadow.
   - Dark ink notation on white, with grey staff lines.
   - Pill-shaped transport bar with an ink-filled Play button, a grape progress fill, and an ink-filled selected preset.
   - Header tiles as flat white rounded rectangles, and a grape combo sticker tilted about −3°.
5. Before starting (Thunder Beat Easy ends after about 7 s), `tap` preset 75. `snapshot_ui` header shows "<round(0.75 × bpm)> BPM at 75%", and the Speed value reads "75%". `tap` preset 100 to restore it.
6. `tap` `gameplayMainPlayPauseButton` and give **no input**. The iPad keyboard listener is a stub, and the chart has eighth notes throughout, so this run only produces automatic misses. Within about 2 s:
   - `snapshot_ui` shows the combo sticker reading "0×" with "Combo break", and `gameplayJudgment` labelled **Miss**.
   - `screenshot` shows a pale grape wash on the current measure, an ink playhead line with a top dot inside that wash, and a tomato Miss pill beside the playhead.
   - Notation is positioned as before, with the playhead over the note columns.

   The Step 7 hosted *Playing* case proves the Perfect pop in the full gameplay gallery; the hosted all-accuracy pop test (`GameplayJudgmentPopTests`) renders Perfect, Great, Good and Miss pops, not live.

### C. Live gameplay, Dark

1. `stop_app_sim`, then `launch_app_sim` with `launchArgs: ["-UITesting", "-ResetState", "-appearanceMode", "dark"]`.
2. Repeat B3–B6.
3. Compare the screenshot to the **Gameplay, dark mode** board:
   - Ground `#1D182B`, with the card and tiles in `#2C2542`.
   - Outlines in `#7D72A3`.
   - Notation in light ink, with clearly visible staff lines.
   - The Play button and the selected preset inverted (light fill, dark glyph).
   - Legible Miss pill and wash.
   - Nothing on screen still looks like the old fixed-dark stage or uses vermillion.

### D. Background music unavailable state, live

1. `launch_app_sim` with `launchArgs: ["-UITesting", "-ResetState", "-UITestingBGMFailure", "-appearanceMode", "light"]`, then open gameplay as in B3.
2. `snapshot_ui` shows `gameplayBGMAlertBar` containing "Background music unavailable." and "UI test injected failure", and no system alert.
3. `screenshot`: a pink bar with a warning icon sits above the sheet card.
4. `tap` Dismiss. `snapshot_ui` no longer contains `gameplayBGMAlertBar`.

### E. States that cannot be triggered on a simulator (hosted screenshots)

Loading and notation failure finish too fast or need corrupt data, and MIDI hardware is absent. These come from the Step 7 gallery:

1. Run `xcodebuild test … -only-testing:VirgoTests/GameplayStateGalleryTests` with `TEST_RUNNER_VIRGO_SCREENSHOT_DIR=<scratchpad>/gallery`. The suite passes.
2. Open each PNG and compare it to the **States** board:
   - Loading: the card is in place with "Getting the chart ready…" and a grape bar.
   - Notation failed: a warning title "This chart can't be shown", the reason, and an ink "Back to songs" pill.
   - MIDI lost: a pink bar "MIDI kit disconnected." with a Resume button, above the sheet.
   - BGM bar.
   - Combo break: a flat "0× Combo break" sticker and a tomato "Miss" pop.
3. Check all of these in both Light and Dark.
4. The layout-jump assertion in the same suite passes.

### F. Live playback smoothness on the largest bundled chart (replaces the ticket's "checked by eye")

The Step 3 (f) invariant only proves the sheet input stays equal. This section checks real frames, comparing the branch against a baseline.

1. **Baseline:**
   - Use a `git worktree` at main `47068aeb`.
   - `build_run_sim` with `launchArgs: ["-UITesting", "-ResetState", "-appearanceMode", "dark"]`.
   - Navigate as in `GameplayViewUITests.testGameplayOpensImportedSoukyuuFixture`: song 蒼穹への翔歌 (hapadona feat. Suno AI), but choose **Expert** (level 87).
   - `record_sim_video` with `start: true, fps: 30, outputFile: <scratchpad>/baseline.mp4`, then `tap` Play.
   - Let it play for 20 s, spanning at least two row auto-scrolls, then `record_sim_video` `stop: true`.
2. **Branch:** repeat on the branch build in the same simulator, writing `<scratchpad>/branch.mp4`.
3. **Extract frames:**
   - `ffmpeg -i <file> -vf fps=30 <dir>/%04d.png` for each video.
   - Then `ffmpeg -i <file> -vf mpdecimate -loglevel debug -f null -` for each, to count frames dropped as duplicates.
4. **Pass criteria:**
   - The branch's duplicate-frame ratio during playback is no more than **5 percentage points** above the baseline's.
   - Viewing the frames around each row change, the auto-scroll animation spans a comparable number of distinct frames in both runs.
   - The playhead and wash advance with no freeze longer than about 100 ms (three identical consecutive frames while the beat is moving).

   No profiling infrastructure is added.

## Handoff

- PR description lists any Step 0 baseline flakes. It also notes the deliberate deviations: bar lines in the ink tier and no measure numbers, both because the package is unchanged.
- The final diff touches no `VirgoApp.swift`, `SessionResultsView.swift`, `Packages/DrumNotation/**`, `VirgoTests/Goldens/**` or SwiftData model files, and contains no committed screenshots.
