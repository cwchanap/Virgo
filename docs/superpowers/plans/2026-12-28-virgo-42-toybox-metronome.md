# VIRGO-42 — Toybox metronome screen: implementation plan

2026-12-28 · [VIRGO-42](https://app.plane.so/cwchanap/browse/VIRGO-42/) (was HPA-1022) · [Design spec](../specs/2026-12-28-virgo-42-toybox-metronome-design.md) · Base main `566cb77`

One PR for the whole ticket. The spec owns the design values and decisions. This file owns the order and the checks. Tests change in the same step as the code they cover, and after each step the app builds and `VirgoTests` passes.

## Steps

### 1. Pieces

Nothing on screen changes in this step.

- [ ] Give the shared pale tint its two named strengths, card and pad, in `ToyboxThemeHex`. Song cards keep theirs. Add the contrast test (check B.8) beside the one for song cards.
- [ ] Let `ToyboxRoundIconButton` pass on a shadow. The default stays none.
- [ ] Add `MetronomeBeatRow` and the step button style beside the screen, with previews in Light and Dark and tests for the row.
- [ ] Add `MetronomeControls` with its unit tests (checks B.3 to B.5).

### 2. Switch to the new screen

- [ ] Rebuild `MetronomeView`: `MetronomeControls` and the three arrangements, as the spec describes.
- [ ] Paint the Toybox ground for Metronome in `ToyboxAppShell`, and update the test that expects the old ground there.
- [ ] Delete everything the spec lists under "Removed", with the tests that only covered it, in `MetronomeBasicTests` and `ComponentRefactoringTests`. Keep the engine tests in `MetronomeBasicTests`.
- [ ] Move the tests that know the old screen to the new one: "Test Click" in `ToyboxAppShellEnvironmentTests`, the practice tips test in `SwiftUIRenderingSettingsAndHeaderTests`, and the short window test in `ToyboxAppShellTests+Hosted`, which checks that Play/Stop can be reached instead of a scroll range above 100pt. Update the comments in `ContentView` and `ToyboxAppShell` that describe the old screen.
- [ ] Add the hosted tests of parts B and C.

### 3. UI tests, guidance and live checks

- [ ] UI tests: `requireMetronomeContent` and `setNonDefaultBPM` look for accessibility identifiers instead of the old tagline, heading and "+10" text. The swipe before "+10" goes, because the button is now visible in the default window.
- [ ] Add one UI test for Play and Stop (check B.6).
- [ ] `CLAUDE.md`: Metronome is on Toybox, the shell paints its ground, and beat pads join the list of places that reuse the candy colours.
- [ ] Run all the checks below.

## E2E acceptance criteria (run by an agent)

Live checks run on one platform, an iPad simulator, through XcodeBuildMCP. The agent compares each screenshot with the ticket's boards for layout, colour and hierarchy. Where the spec names a difference from a board, the spec wins.

### A. Automated gates

1. `swiftlint lint` reports no new errors.
2. `VirgoTests` and `VirgoUITests` pass on macOS, run serially with parallel testing off.
3. `ToyboxTypeAccessibilityTests` pass on an iPad simulator (`test_sim`, parallel testing off). This also proves that the iPad build works, and it is the only suite that runs check C.7.
4. `grep -rnE "MetronomeSettingsView|MetronomeButtonStyle|MetronomeComponent|BeatIndicatorState|PracticeTipRow|Perfect your timing" Virgo VirgoTests VirgoUITests --include=*.swift` finds nothing.
5. `git diff --name-only` against the base lists no file named `Metronome*Engine.swift`.

### B. Behaviour (macOS tests, with the recording audio driver)

Checks 3 to 5 test `MetronomeControls` with a sleep that the test ends itself, so no check depends on real time. The engine does not start its timer in tests, but a tempo or signature change while it runs does start a real one. So every running test stops the engine at the end.

1. **One lit beat:** for 2 to 5 beats and every lit position, exactly one pad reads "playing". With no lit beat, none does. In every case beat 1 is the larger pad and reads "downbeat".
2. **Play and Stop:** in the hosted screen, Play starts the engine with the tempo and signature on screen, and one pad is lit. Stop leaves none lit.
3. **Tempo while running:** after three steps of +1 the chosen tempo is 123 and the engine still has 120. When the wait ends, the engine gets 123, once. With Stop before the end of the wait, or when the screen goes away, it gets nothing. Play after such a Stop starts at 123.
4. **Limits and stopped changes:** −10 at 65 gives 60 and +10 at 195 gives 200. While stopped, tempo and signature changes do not reach the engine until Play.
5. **Signature while running:** going from 5/4 to 2/4 gives the engine 2/4 at once and leaves at most one of two pads lit. With a tempo change waiting, the engine has both new values at once, and nothing more arrives when the wait would have ended. Test plays exactly one accented click at the current volume, running or stopped. The test counts only clicks without a scheduled time, because the timer's own clicks always have one.
6. **UI test, default Mac window:** Play and +10 can be clicked without scrolling. After Play the button reads "Stop" and a pad reads "playing". After Stop no pad does.
7. **Kept state:** the existing UI test still finds 130 BPM after visiting other tabs.
8. **Contrast:** for the four pad colours in Light and Dark, the number has at least 3:1 on the pad tint (`ink`) and on the full colour (`textOnCandy`).

### C. Hosted renders (macOS unit tests, PNGs written to `TOYBOX_ARTIFACT_DIR`)

Sizes are the space above the dock. Light and Dark each.

1. **1280 × 744:** running 4/4 on beat 2 matches the update board. Stopped, and 5/4 on beat 1, match the states board.
2. **1024 × 452 (default Mac window) and 834 × 1106:** match the states board. Everything is visible without scrolling, and Play/Stop is fully inside the viewport.
3. **390 × 756:** stopped 4/4 and running 5/4 match the states board, with nothing cut or overlapping.
4. **Confetti:** at 1100, 1180 and 1280 wide there are at least 8pt between every shape and the card with its shadow. At 1099 there is no confetti.
5. **Tight windows:** at 320 × 480 and 520 × 392 the screen scrolls, nothing is wider than the window, and Play/Stop can be reached.
6. **In the shell:** with Metronome selected, the band behind the dock has the Toybox ground.
7. **Large text (iPad simulator, in `ToyboxTypeAccessibilityTests`, which CI runs there):** at xxxLarge and at the largest accessibility size, nothing is wider than the window at 320, 390, 799, 800, 834 and 1180pt.

### D. Live (XcodeBuildMCP, iPad Pro 11-inch, landscape, Light, then the screenshots again in Dark)

Launch with `-UITesting -ResetState`, tap Start, tap Metronome in the dock.

1. `screenshot`: the stopped state matches the states board, with confetti on both sides and Play visible without scrolling.
2. Tap +10, then Play. `snapshot_ui` shows "130 BPM", "Stop" and one pad that reads "playing". `screenshot` matches the update board apart from the tempo and the lit beat.
3. While it runs, drag the tempo slider to its right end. The number reads 200 and beats go on.
4. Tap 5/4: five pads, one lit. Tap Songs, then Metronome: still 200, 5/4 and running.
5. Tap Stop: no pad is lit and the button reads "Play".
6. Rotate to portrait: the layout matches the states board at 834pt.

An agent cannot hear the clicks. B checks the calls to the audio driver, and the existing engine tests cover the sound's timing.

## Handoff

The implementation PR lists what differs from the board on purpose: the app's own confetti shapes and slider knob, a card narrower than 900pt in windows narrower than about 1270pt so it clears the confetti, and the short arrangement for the default Mac window.
