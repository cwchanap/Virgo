# HPA-1014 — Toybox start screen and floating dock

2026-12-14 · Proposed · [HPA-1014](https://linear.app/cwchanap/issue/HPA-1014/ui-app-shell-start-screen-and-floating-dock) · [Roadmap](https://linear.app/cwchanap/issue/HPA-1012/roadmap-toybox-ui-redesign-for-the-whole-app) · [Implementation plan](../plans/2026-12-14-hpa-1014-toybox-app-shell.md)

Baseline: main `f8ac1fd50de69deaea3f11a5c90857be0d25efd7` after [foundations #71](https://github.com/cwchanap/Virgo/pull/71). This is the first screen migration, not a second design system. Use the **Start**, **Dock at full width** and **Dock at narrow width** boards in the ticket's `toybox-02-app-shell.html` resource. The Songs content behind the dock illustrates placement only.

## Player journey and ownership

Start opens Songs. Selecting another destination and coming back keeps the same view, including typed search, list position, subtab and pushed detail. Scores opens today's **Downloaded Songs** library: keeping its delete action reachable is intentional until the song-sheet and Scores migrations. Back still reaches the start screen. Launching a chart removes the entire shell, including its shortcuts, until gameplay and its results end.

| Order / Mac key | Label · SF Symbol | Existing content | Button identifier |
|---|---|---|---|
| 1 | Songs · music.note.list | NavigationStack → SongsTabView | dock.songs |
| 2 | Metronome · metronome | MetronomeView | dock.metronome |
| 3 | Scores · trophy | LibraryView (already owns its stack) | dock.scores |
| 4 | Settings · gearshape | NavigationStack → SettingsView | dock.settings |

Use one ordered destination enum and one selection (default Songs). Bind the four native buttons to it. Cmd-1…4 on macOS belong to those buttons, not an app-wide monitor. Reselecting the current destination does nothing. Each exposes its full spoken label and selected trait even when the visible label disappears. Decorative symbols are not separate stops. Keep a real accessibility container named `appTabShell` with independently queryable children; verify the parent identifier does not replace the four button identifiers. Remove Profile's route and `ProfileView.swift`; do not redirect it, alter SwiftData or remove `Song.isSaved`.

## Start and preparation

Keep the outer NavigationStack and Start NavigationLink in `MainMenuView`. Preserve `logoText`, `subtitleText` (the new tagline), `startButton` and Debug-only clear, with explicit confirmation and Cancel. The callback still clears local data; do not promise that it reseeds. Replace the animated note, old typography and tempo mark, not startup behavior.

At 1280 × 832 use the following default-point targets. Fit smaller windows by scaling the decorative group and wordmark, wrapping the tagline and allowing vertical scrolling before clipping controls. Keep debug clear reachable without overlap. No fixed canvas for interactive layout.

- Center the intro with 34-point gaps: **Drum practice for iPad and Mac** (uppercase Rubik 800, 13, 36 high), **VIRGO** (Rubik 900, 156, sun sticker, 200 high, 56 horizontal padding, radius 52, 6 outline, 14 hard shadow, −3°), then **Read the notes. Hit the drums. Get a score.** (22 bold).
- **Start** is an upright ink pill with play symbol (32), 30 extra-bold title, 300 × 84, radius 42, 3 outline and 8 pressed-offset shadow. **Clear database (debug)** is a text action at the bottom with a 44-point target and 16-point margin, never in Release.
- Draw the six clipped circles in SwiftUI, behind the content, hidden from accessibility and hit testing. The reference outer circles are sky, tomato, mint and grape, with smaller pink and sun accents. These are decorative, not judgments or controls. Use normalized board coordinates, not song IDs, a BPM label or preview audio.
- In `ContentView.startupPreparationView`, keep `ProgressView` and `startupPreparationView` identifier on the new ground. No forced delay, extra network request or change to startup seeding.

Resolve `ToyboxTheme.resolve(colorScheme)` inside content receiving the effective scheme. Keep `.appThemeRoot()` and `.preferredColorScheme(...)` inside MainMenuView for the old descendants. **No changes to VirgoApp, WindowGroup or rootView**: their type signature affects macOS restoration. Use the existing Rubik weight-axis API, ToyboxCandy, `.toyboxSurface()` and `.toyboxSlab(...)`. Use shell-local hero sizing rather than stretching the 20/24-point header sticker or globally resizing ordinary ink pills. Keep theme-selected fill/text inversion and textOnCandy in Dark; preserve Dynamic Type for live text and controls.

## Dock layout and lifetime

Use a bottom safe-area inset on the shell, not a floating overlay on the root window. Center the card 20 points above the safe edge. The reference has a 3-point inset outline, 5 points of inner breathing room (8 total from edge), radius 36, hard shadow 6 and 4-point gaps. Buttons are at least 52 high, radius 26, 21-point icons, 10-point icon gap, 16 extra-bold labels and 20 horizontal padding. Use selectedFill/selectedText on the active pill; inactive ink on card. No extra border per item.

Fit against the **available content width**. Prefer one row of untruncated labels at intrinsic size. When it does not fit, use one row of four icon-only buttons (64 × 52 at the 520-point board; 284 total including gaps and card padding). Allow tighter horizontal padding down to 44-point targets on narrower windows. Only the dock changes layout: resizing must not replace the destination hierarchy or duplicate active shortcuts. Verify that the last row can scroll fully above the inset, including under large text and in a short Mac window.

Keep the startup / selected chart / shell branches of `ContentView.currentContent` mutually exclusive. Preserve gameplay entry's stop calls and root-owned services, query filtering and startup overrides. No hidden shell behind gameplay, no transition retaining both trees, no requirement to persist destination-local UI across shell destruction.

Within the shell, retain **visited** destinations in fixed identity slots (e.g. fixed ZStack children with a monotonic visited set). Do not create Metronome eagerly: `MetronomeSettingsView.onAppear` configures the shared engine. Do not remount it on each switch either: it owns temporary BPM and time signature. Keep observation of beats in the child, not selection state. Hide inactive slots visually and from accessibility, hit testing and focus; dismiss stale text focus. Don't assume opacity invokes disappearance callbacks.

One important exception to passive hiding is Settings → Input. Its device monitoring, MIDI learn and local key capture must not remain active in another destination. Propagate active/inactive state into that subtree and pair it with actual appearance/disappearance; reuse current teardown and test-mode guards, cancel transient capture on exit and restore monitoring only when visible again. Preserve the selected detail and settings. No redesign of input mapping. Never let hidden controls steal keys or start a second monitor.

## Acceptance boundary

Compare Start and dock in Light and Dark at both board widths; check System through a scheme change. Verify keyboard, VoiceOver, last-row clearance, restoration on repeated launch, destination state and chart/result exclusivity as specified in the plan. Defer destination visuals, actual score history, icon replacement and Engraved cleanup to their own tickets. No feature flag, storage migration, gameplay change, new artwork dependency or iPhone target.
