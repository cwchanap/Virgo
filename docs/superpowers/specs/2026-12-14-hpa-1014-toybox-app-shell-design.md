# HPA-1014 — Toybox start screen and floating dock

2026-12-14 · Proposed · [HPA-1014](https://linear.app/cwchanap/issue/HPA-1014/ui-app-shell-start-screen-and-floating-dock) · [Roadmap](https://linear.app/cwchanap/issue/HPA-1012/roadmap-toybox-ui-redesign-for-the-whole-app) · [Implementation plan](../plans/2026-12-14-hpa-1014-toybox-app-shell.md)

Baseline: main `f8ac1fd50de69deaea3f11a5c90857be0d25efd7` after [foundations #71](https://github.com/cwchanap/Virgo/pull/71). This is the first screen migration, not a second design system. Use the **Start**, **Dock at full width** and **Dock at narrow width** boards in the ticket's `toybox-02-app-shell.html` resource. The Songs content behind the dock illustrates placement only.

## Player journey and ownership

Start opens Songs. Selecting another destination and coming back keeps the same view, including typed search, list position, subtab and pushed detail. Scores opens today's **Downloaded Songs** library: keeping its delete action reachable is intentional until the song-sheet and Scores migrations. Start is a one-way entry for the lifetime of this menu instance; Back pops a destination’s detail, not the shell. Launching a chart removes the entire shell, including its shortcuts, until gameplay and its results end.

| Order / Mac key | Label · SF Symbol | Existing content | Button identifier |
|---|---|---|---|
| 1 | Songs · music.note.list | NavigationStack → SongsTabView | dock.songs |
| 2 | Metronome · metronome | MetronomeView | dock.metronome |
| 3 | Scores · trophy | LibraryView (already owns its stack) | dock.scores |
| 4 | Settings · gearshape | NavigationStack → SettingsView | dock.settings |

Let `ToyboxAppShell` own one ordered `AppDestination: String, CaseIterable` enum, selection (default Songs) and visited set. Derive the identifier from `dock.` plus the raw value, and the shortcut digit from the one-based case order. Bind the four native buttons to it. Cmd-1…4 on macOS belong to those buttons, not an app-wide monitor. Reselecting the current destination does nothing. Each exposes its full spoken label and selected trait even when the visible label disappears. Decorative symbols are not separate stops. Keep a `.contain` accessibility container named `appTabShell` with independently queryable children; verify the parent identifier does not replace the four button identifiers. Remove Profile's route and `ProfileView.swift`; do not redirect it, alter SwiftData or remove `Song.isSaved`.

## Start and preparation

Remove the outer `NavigationStack` in `MainMenuView`: without `TabView` separating it from the three destination stacks, detail pushes could target the wrong stack or cover the dock. A native Start `Button` sets local `@State private var started = false` to true. Switch between `startScreen` and `ContentView()` rather than stacking them. Debug clear remains available before Start on a fresh launch. Preserve `logoText`, `subtitleText` (the new tagline), `startButton` and Debug-only clear, with explicit confirmation and Cancel. The callback still clears local data; do not promise that it reseeds. Replace the animated note, old typography and tempo mark, not startup behavior.

At 1280 × 832 use the following default-point targets. Fit smaller windows by scaling the decorative group and wordmark, wrapping the tagline and allowing vertical scrolling before clipping controls. Keep debug clear reachable without overlap. No fixed canvas for interactive layout.

- Center the intro with 34-point gaps: **Drum practice for iPad and Mac** (uppercase Rubik 800, 13, 36 high), **VIRGO** (Rubik 900, 156, sun `ToyboxSticker.virgo` hero variant, 200 high, 56 horizontal padding, radius 52, 6 outline, 14 hard shadow, −3°), then **Read the notes. Hit the drums. Get a score.** (22 bold).
- **Start** is an upright ink pill with play symbol (32), 30 extra-bold title, 300 × 84, radius 42, 3 outline and 8-point hard shadow (`ToyboxMetrics.confirmShadow`) consumed on press. **Clear database (debug)** is a text action at the bottom with a 44-point target and 16-point margin, never in Release.
- Extend the drawing in `ToyboxDrumRing` with a decorative variant: candy rim, white head (62% diameter), dark dot (16%) instead of BPM, 4-point outlines and 8-point hard shadow. Clip behind the intro; no preview action, hit testing or accessibility stops. Normalize the reference (left, top, diameter) values to the 1280 × 832 board, keeping the rings circular: sky (−70, −80, 300), tomato (1010, −110, 360), mint (−120, 560, 380), grape (1060, 540, 250), pink (860, 640, 130), sun (330, 110, 96).
- In `ContentView.startupPreparationView`, keep `ProgressView` and `startupPreparationView` identifier on the new ground. No forced delay, extra network request or change to startup seeding.

Resolve `ToyboxTheme.resolve(colorScheme)` inside content receiving the effective scheme. Keep `.appThemeRoot()` and `.preferredColorScheme(...)` inside MainMenuView for the old descendants. **No changes to VirgoApp, WindowGroup or rootView**: their type signature affects macOS restoration. Use the existing Rubik weight-axis API, ToyboxCandy, `.toyboxSurface()` and `.toyboxSlab(...)`. Make outline width configurable on the sticker spec and add defaulted `minHeight` and `shadowOffset` to `ToyboxInkPillButtonStyle`, using half the resolved minimum height for radius. Set the Start font on its label. Existing compact/regular stickers and ordinary pills must render unchanged. Keep theme-selected fill/text inversion and textOnCandy in Dark; preserve Dynamic Type for live text and controls.

## Dock layout and lifetime

Use a bottom safe-area inset on the shell, not a floating overlay on the root window. Center the card 20 points above the safe edge. The reference has a 3-point inset outline, 5 points of inner breathing room (8 total from edge), radius 36, hard shadow 6 and 4-point gaps. Buttons are at least 52 high, radius 26, 21-point icons, 10-point icon gap, 16 extra-bold labels and 20 horizontal padding. Use selectedFill/selectedText on the active pill; inactive ink on card. No extra border per item.

Fit against the **available content width**. Use a dedicated `ToyboxDock`, not the differently sized segmented control. Follow `ToyboxSegmentedControl` for grouping and `.isSelected`. Use `ViewThatFits(in: .horizontal) { labeledRow; iconRow }` with an intrinsically sized, untruncated first row. When it does not fit, use one row of four icon-only buttons (64 × 52 at the 520-point board; 284 total including gaps and card padding). Use just those two layouts. Check fit at 320 points and test Cmd-2 in narrow mode; share the same idempotent selection action in both rows. Resizing must not replace the destination hierarchy. Verify that the last row can scroll fully above the inset, including under large text and in a short Mac window.

Keep the startup / selected chart / shell branches of `ContentView.currentContent` mutually exclusive. Preserve gameplay entry's stop calls and root-owned services, query filtering and startup overrides. No hidden shell behind gameplay, no transition retaining both trees, no requirement to persist destination-local UI across shell destruction.

Give the shell a `@ViewBuilder` destination closure. Retain **visited** destinations in fixed ZStack slots using a monotonic visited set; build each destination only inside its visited branch. Do not create Metronome eagerly: `MetronomeSettingsView.onAppear` configures the shared engine. Do not remount it on each switch either: it owns temporary BPM and time signature. Keep observation of beats in the child, not selection state. Share the kept-mounted layer modifier extracted from `ToyboxListDetailFrame` (opacity, hit testing, accessibility hiding and disabled state). Resign stale focus on selection changes in the shell. Don't assume opacity invokes disappearance callbacks.

One important exception to passive hiding is Settings → Input. Its device monitoring, MIDI learn and local key capture must not remain active in another destination. Set an `isDestinationActive` environment value per slot (defaults to true outside the shell). Reconcile `appeared && isDestinationActive` on entry and activation changes, explicitly deactivating on disappearance even if there is no further render. Make transitions idempotent. Gate device and preview monitoring with an injectable `monitorsHardware` that defaults off in unit and UI tests. Always cancel learn and key capture on exit; removing the overlay runs its existing monitor teardown. On Mac pass through any Command-modified event before binding a key. Preserve mappings and the pushed detail while inactive.

## Acceptance boundary

Compare Start and dock in Light and Dark at both board widths; check System through a scheme change. Verify keyboard, VoiceOver, last-row clearance, restoration on repeated launch, destination state and chart/result exclusivity as specified in the plan. Defer destination visuals, actual score history, icon replacement and Engraved cleanup to their own tickets. No feature flag, storage migration, gameplay change, new artwork dependency or iPhone target.
