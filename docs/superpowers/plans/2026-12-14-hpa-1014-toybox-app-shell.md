# HPA-1014 — Toybox app shell: implementation plan

2026-12-14 · [Linear HPA-1014](https://linear.app/cwchanap/issue/HPA-1014/ui-app-shell-start-screen-and-floating-dock) · [Design spec](../specs/2026-12-14-hpa-1014-toybox-app-shell-design.md) · Main `f8ac1fd50de69deaea3f11a5c90857be0d25efd7`

Continue this draft as one screen PR. These are future implementation steps, not completed tests. Keep the app launch signature, SwiftData schema, audio engines, seeding and gameplay logic unchanged. The synchronized Swift groups pick up files in the target folders; avoid unrelated project churn.

## 1. Establish a shell contract

- [ ] Capture the baseline on a disposable UI-test store: Start → Songs → Library → delete a seeded download; Start → chart → exit. Note the actual accessibility hierarchy and the macOS back path. Consult all three HPA-1014 HTML boards before styling.
- [ ] Add `Virgo/views/AppDestination.swift` with the four cases and stable label, symbol, ID and command-digit mapping from the design. Keep selection and a visited set local to the mounted shell, initially Songs only. No persisted tab, view erasure or history router.
- [ ] Add `VirgoTests/AppDestinationTests.swift`: assert ordered metadata, unique shortcuts/IDs, initial selection, idempotent reselect and Songs → Settings → Songs retaining both visited slots. Test the real selection value used by the view, not a second model built for tests. Keep existing startup and navigation tests.

## 2. Replace menu visuals, not the launch graph

- [ ] In `Virgo/views/MainMenuView.swift` retain the outer stack, NavigationLink, model context and internal appearance modifiers. Render a scheme-reading child inside those modifiers. Delete the legacy note, underline, infinite animation and obsolete local theme/state. Keep the existing root identifier contracts. Build the centered hero and clipped procedural ring backdrop using the spec and foundation helpers; hide only decoration from assistive technology.
- [ ] Style the primary NavigationLink itself, not a button nested inside it. Use the shared slab for the hero-specific ink pill geometry. Keep `#if DEBUG` clear as a destructive text action with `.toyboxConfirmation` and the existing callback. Check Cancel and Escape without deleting real data.
- [ ] Update only the preparation surface in `Virgo/views/ContentView.swift`; keep `isPreparingStartupData`, the existing progress indicator and the startup branch priority. No new splash timer. Exercise a reset launch without requiring a transient frame to appear in every UI test.
- [ ] In `VirgoUITests/UITestHelpers.swift` and `VirgoUITests/VirgoUITests.swift`, replace literal Music App/START assumptions with the real identifiers and new copy. Preserve the helper's already-open Songs and preparation paths. Check Start, Back and rapid relaunch with a visible main window.

## 3. Swap the five tabs for one retained, adaptive shell

- [ ] In `ContentView.tabShell`, remove TabView, tags, tab chrome, old selection integer and placeholder. Keep `currentContent` branching and playback shutdown. Pass the existing Songs bindings, preview-selection policy, save and chart callbacks through unchanged. Keep LibraryView's own stack. Delete `Virgo/views/ProfileView.swift`, including its preview, and search for remaining references.
- [ ] Add a screen-local `Virgo/views/ToyboxAppShell.swift` with fixed destination slots. Keep each slot mounted from first visit until shell teardown. Inactive slots are transparent, disabled, outside hit testing and accessibility; relinquish first responder when switching. Check that inactive navigation titles, focus and key equivalents do not leak. Resizing changes the dock only. Test that Metronome's first visit, not shell launch or reselect, is when its settings view first configures the shared engine.
- [ ] In `Virgo/views/ToyboxDock.swift`, apply the spec's inset, sizes, style, labels and selected traits. Use a horizontal fit test with intrinsic, non-truncating label widths and an icon-only fallback. Share one action per destination across layouts. Scope Command shortcuts to the mounted dock on macOS. Keep clear of the safe area and account for the shadow. Check the last row of Songs and Library and the shortest supported window; if a fixed-height stack overflows, make that content scroll without restyling it or nesting a list inside a second scroller.
- [ ] For retained Settings, pass a shell-local visibility signal to `Virgo/views/InputSettingsView.swift` (active by default outside this shell). Reconcile **visible detail AND selected destination** on appearance, disappearance and selection changes. Stop MIDI monitoring and cancel learn on deactivation. On Mac explicitly call `stopKeyEventMonitoring()` as well as `cancelKeyCapture()`: the latter alone only clears state. Do not bind a dock shortcut as a drum key; forward Cmd-1…4 past the local key monitor to the buttons. Keep hardware guards under tests. Avoid double starts on return; don't clear a stored mapping or pop the detail.
- [ ] Cover the visibility transitions with existing injectable input collaborators or focused lifecycle tests. Include leaving during capture, re-entering and popping the detail. Check an ordinary mapping still works separately. Verify no hidden audio preview or MIDI subscription is introduced; keep the engine's existing playback policy.

## 4. Prove behavior through the app

- [ ] Update `VirgoUITests/VirgoUITests.swift` and shared helpers to select by button ID and wait for destination-specific content, not a label on the dock. Exercise all four buttons and macOS Cmd-1…4; assert exactly one selected destination, no Profile or system tab bar, and the Scores button opens Downloaded Songs. Retarget `SongsTabUITests.testLibraryDeleteButtonRemovesDownloadedSong` to Scores without weakening its row/count checks. Audit remaining label-based navigation callers.
- [ ] With enough seeded rows to scroll, record a visible row and offset, switch away and back and check the same anchor within layout tolerance. Independently retain a search query and Server subtab, Settings pushed detail and non-default metronome state. Verify the last actionable row's frame clears the dock and remains hittable. Resize wide → narrow → wide with selection and search intact.
- [ ] In `GameplayViewUITests.swift` and `GameplayBGMFailureUITests.swift`, prove the shell and dock exist **before** starting. Check one window containing `gameplayRoot`, zero `appTabShell` and zero dock controls while playing, including the failure path. Verify shell absence through results, no shortcut-driven switch, then one shell after dismissal. Don't count auxiliary macOS windows or use absence of a system tab bar as the only check.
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
