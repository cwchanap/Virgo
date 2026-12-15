# HPA-1014 — Toybox app shell: implementation plan

2026-12-14 · [Linear HPA-1014](https://linear.app/cwchanap/issue/HPA-1014/ui-app-shell-start-screen-and-floating-dock) · [Design spec](../specs/2026-12-14-hpa-1014-toybox-app-shell-design.md) · Main `f8ac1fd50de69deaea3f11a5c90857be0d25efd7`

Continue this draft as one screen PR. These are future implementation steps, not completed tests. Keep the app launch signature, SwiftData schema, audio engines, seeding and gameplay logic unchanged. The synchronized Swift groups pick up files in the target folders; avoid unrelated project churn.

Run the macOS unit and UI suites in §5 after each step. Change callers and tests in the same commit as the behavior they exercise.

## 1. Make Start a state transition, then style it

- [ ] Capture a baseline with a disposable store. Check Start → Library → delete and Start → chart → exit. Compare all three HPA-1014 boards. First prototype a plain Start button in `Virgo/views/MainMenuView.swift` switching on local `@State private var started = false`. Remove the outer stack and Start link. Keep the model context and appearance modifiers on a stable group enclosing both branches. On Mac and iPad, verify Settings → Input → Back returns to Settings, not Start. Repeat after replacing the tabs.
- [ ] In `Virgo/components/Toybox/`, extend `ToyboxSticker.swift` (hero kind, configurable outline width, existing tilt and label), `ToyboxButtons.swift` (ink pill geometry defaults matching today's pill, custom height, radius and press offset per spec) and `ToyboxDrumRing.swift` (shared drawing with a decorative dot instead of BPM). Add default-vs-hero checks to Toybox rendering tests, including disabled/pressed styling and no decorative labels.
- [ ] Replace the animated note, underline and legacy copy with the hero, six clipped rings and Start pill from the spec. Read the effective scheme inside the appearance modifiers. Keep `logoText`, `subtitleText`, `startButton` and the Debug-only destructive clear action with `.toyboxConfirmation`; check Cancel and Escape on a disposable store. In `ContentView.startupPreparationView` update the ground only, preserving progress, ID, branch priority and seeding. No artificial delay.
- [ ] Update `VirgoTests/SwiftUIRenderingSettingsAndHeaderTests.swift` (“START” → “Start”), `VirgoUITests/UITestHelpers.swift` and `VirgoUITests/VirgoUITests.swift` now. Replace “Music App” and uppercase Start assumptions, retain already-open Songs and preparation paths, and check Start and rapid relaunch with a visible main window.

## 2. Make retained Input safe before wiring the shell

- [ ] Add a destination-active environment key defaulting to true. In `Virgo/views/InputSettingsView.swift`, keep settings load and event wiring on appearance. Reconcile the effective state via `.onChange(of: appeared && isDestinationActive, initial: true)` with a guarded transition so each activation starts once. On disappearance set appeared false **and** explicitly deactivate: a popped detail may not render another change. Let `startMonitoring()` refresh sources on activation (call `refreshSources()` directly when listeners are disabled), stop preview and registry on exit, cancel MIDI learn and key capture, and preserve saved mappings. No new parameter on the Settings link.
- [ ] Add an init override `monitorsHardware` defaulting to the existing non-test/non-UI-test predicate. Gate only listener operations, not transient-state cleanup. In the macOS monitor return Command-modified events unchanged before handling a key. Cancel via `cancelKeyCapture()`; the overlay's existing disappearance path removes the monitor. Don't add a second stop on destination changes.
- [ ] Host Input with a fake source provider and counting `sourceChangeListener` and `packetListener` through the existing registry and preview injections; opt in to monitoring **only with fakes**. Assert one start each, one stop on deactivation during learn, no capture while hidden, exactly one restart on return and final stop on pop. Include repeated notifications and pop while already inactive. With default test guards expect no listeners. On Mac confirm overlay removal clears `keyMonitor` on the mounted view, Command shortcuts never become bindings, and an ordinary key still binds.

## 3. Build and test the retained shell in isolation

- [ ] Extract the four hide-but-keep modifiers in `ToyboxListDetailFrame.swift` into one `ViewModifier` under `Virgo/design/Toybox/`. Reuse in both places and run the existing list/detail tests. Keep focus resignation specific to the shell.
- [ ] In `Virgo/views/ToyboxAppShell.swift`, define the ordered destination enum, derived IDs and shortcut digits, local selection and visited set (Songs only initially). Accept a generic `@ViewBuilder` closure from destination to content. Use fixed slots, not a switch that recreates screens. Provide the active environment value around each slot **including** its stack. Clear stale focus, never pop a hidden stack, and make reselection a no-op.
- [ ] Put `ToyboxDock.swift` in the bottom safe-area inset. Follow the spec's two single-row alternatives using horizontal `ViewThatFits`, the segmented control's accessibility pattern and native macOS button shortcuts. Keep `appTabShell` on a containing element. No geometry preference loop or window-wide event monitor.
- [ ] In `VirgoTests/ToyboxAppShellTests.swift` mirror `ToyboxListDetailTests.hostedActivationAndBackSeam` with one `HostedAccessibilitySession`. Supply stand-ins with distinct content labels, appearance counters and a mutable local value. Press each dock label, assert only active content is exposed, first visit mounts exactly once, reselect does not reset state, and Songs → Settings → Songs retains **child** state. Search alone is not proof: `ContentView` owns that binding.
- [ ] Resize that same session 1280 × 832 → 520 × 832 → 1280 × 832. Verify selection, state and spoken labels in both layouts. Use a long local fixture and geometry probes for scroll-anchor retention and final-row clearance, not extra shared seed data or XCUITest window dragging.

## 4. Connect real destinations and migrate callers together

- [ ] Replace `ContentView.tabShell`'s TabView, tags and integer selection with the tested shell. Keep the startup/gameplay/shell branch, playback shutdown, Songs bindings, preview policy, save and chart callbacks unchanged. Use the stack ownership in the spec; Library already has one. Remove `Virgo/views/ProfileView.swift` and its rendering test in `SwiftUIRenderingSettingsAndHeaderTests.swift` now. Search for remaining Profile and old tab callers.
- [ ] Update `VirgoUITests.swift` and helpers in this step: tap all four IDs, use Cmd-1…4 on Mac, wait for destination content rather than dock text, verify one selected item and no Profile or native tabs. Confirm Scores opens Downloaded Songs and retarget `SongsTabUITests.testLibraryDeleteButtonRemovesDownloadedSong` to `dock.scores` without weakening row/count assertions.
- [ ] In `GameplayViewUITests.swift` and `GameplayBGMFailureUITests.swift`, prove the shell and dock exist **before** starting. Check one window containing `gameplayRoot`, zero `appTabShell` and zero dock controls while playing, including the failure path. Verify shell absence through results, no shortcut-driven switch, then one shell after dismissal. Don't count auxiliary macOS windows or use absence of a system tab bar as the only check.
- [ ] Manually switch destinations and back with a real search, scrolled list, Server subtab, pushed Input detail and non-default metronome settings. Verify no eager/repeated configuration, no stale titles or focus, and Cmd-2 works from key capture in a narrow Mac window. Confirm Songs and Library last actions clear the dock in a short window. Check icon-row fit at 320 points.
- [ ] Compare the three boards at 1280 × 832 and 520 × 832 as applicable in Light and Dark. Check System updates, large text, VoiceOver names/selection, input focus and minimum target sizes on Mac and iPad split view. Use temporary screenshots for review, not committed artifacts. Record device and host limitations explicitly.

## 5. Verification and handoff

Use an isolated Debug test store. Run suites serially per repository guidance. Replace the simulator example with an installed **iPad** if necessary.

```sh
swiftlint lint
xcodebuild test -project Virgo.xcodeproj -scheme Virgo -destination 'platform=macOS' -parallel-testing-enabled NO -only-testing:VirgoTests
xcodebuild test -project Virgo.xcodeproj -scheme Virgo -destination 'platform=macOS' -parallel-testing-enabled NO -only-testing:VirgoUITests
xcodebuild build -project Virgo.xcodeproj -scheme Virgo -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M4)'
git diff --check
```

Record exact-head CI and native UI results when execution is enabled. A skipped draft run is not acceptance. Check the final diff for an untouched `VirgoApp.swift`, no new persistence model or generated captures, and no route to Profile. Leave score-history replacement to HPA-1023 and song deletion relocation to HPA-1017. Restore a broken implementation by reverting its shell changes, not by introducing a parallel legacy navigation mode.
