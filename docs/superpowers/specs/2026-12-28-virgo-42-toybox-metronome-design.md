# VIRGO-42 — Toybox metronome screen

2026-12-28 · Proposed · [VIRGO-42](https://app.plane.so/cwchanap/browse/VIRGO-42/) (was HPA-1022) · Roadmap VIRGO-34 · [Implementation plan](../plans/2026-12-28-virgo-42-toybox-metronome.md)

Baseline: main `566cb77`. Both blockers (VIRGO-35 foundations, VIRGO-49 Toybox refresh) are done. VIRGO-39 (song sheet) is planned but not built. Neither ticket waits for the other.

Design source, all attached to the ticket:

- **Update board (2026-12-19):** the running 4/4 state at 1280 × 832, Light and Dark. It wins where boards differ.
- **States board (2026-12-28, `virgo-42-metronome-states`):** drawn for this plan. Stopped, 5/4, the default Mac window, iPad portrait and 390pt.
- **Earlier board (2026-12-12):** history only.

## Goal and scope

Rebuild the Metronome screen in Toybox as one card, following Light and Dark.

In scope:

1. The card: time signature, volume, Test, tempo number, four step buttons, tempo slider, beat row, Play/Stop.
2. Three arrangements: regular, short window and narrow.
3. The Toybox ground behind the dock while Metronome is selected.
4. Removing the old metronome views, including one that no screen uses.

Non-goals:

- Any change to the metronome engines or their timing.
- Tap tempo, subdivisions, saved presets, or remembering the tempo after a restart.
- A keyboard shortcut for Play/Stop.
- Security hardening and rare edge cases.

## Two findings that shape the design

**1. Changing the tempo while it runs restarts the beat.** The engine starts again at beat 1, with an accented click, each time its tempo is set. The old screen sets the tempo and the time signature on every slider step, so a drag from 120 to 160 can fire a burst of dozens of accented clicks. The engine is out of scope, so the screen avoids it: the number and the slider follow the finger at once, and the engine gets the tempo when it has been still for 100 ms. Gameplay's speed slider waits the same time.

**2. The board does not fit the default Mac window.** That window is 1024 × 540, which leaves about 450pt above the dock. The board needs about 680pt, so Play would be below the fold, as Start is today. A short arrangement keeps every control visible.

## Architecture

| Unit | Responsibility |
|---|---|
| `MetronomeView` (rebuilt) | Draws the card, picks the arrangement and connects the controls. |
| `MetronomeControls` (new) | Small main-actor state object: the chosen tempo and time signature, the steps and limits, the wait before a tempo change, the lit beat, and every call to the engine. |
| `MetronomeBeatRow` (new) | Draws the pads from two values: the number of beats and the lit beat, or none. |
| Step button style (new) | The board's 22pt corner, drawn with the shared slab. |
| `ToyboxAppShell` | Paints the Toybox ground for Songs and Metronome. |

The new pieces live beside the screen, because nothing else uses them. `MetronomeControls` takes its sleep function as a parameter, so tests can end the wait themselves instead of racing a clock.

The rest is shared: screen header, card, segmented control, slider, outline and round buttons, confetti. Shared code changes in two places: a pad strength for the pale tint (see Beat row), and `ToyboxRoundIconButton` passes on the shadow that its style already has.

**The controls own the choice, the engine only plays it.** Gameplay uses the same engine and leaves its own tempo in it, so the controls keep their own values and never read them back from the engine.

**One engine, one `MetronomeControls`.** The app creates both, and every window uses them. So two iPad windows, or a Mac window opened again while the metronome plays, always show the same tempo, time signature and waiting change. The choice also survives gameplay, which the old screen forgot. `MainMenuView` gets the controls as a parameter, because a modifier in `VirgoApp` would change the window's content type and break window restoration on macOS.

| Event | What the engine gets |
|---|---|
| Play | The chosen tempo and time signature |
| Stop | Stop. A waiting tempo change is dropped, because Play passes the tempo anyway |
| Tempo change while running | The new tempo, once it has been still for 100 ms, and only if the engine still runs, still has the tempo it had before the change, and that is another one. Each further change starts the wait again |
| Time signature change while running | The new signature at once, and the bar starts again at beat 1. If the engine also lacks the chosen tempo, the wait ends, and the engine is stopped and started once with both values |
| The selected time signature is tapped again | Nothing |
| Any change while stopped | Nothing. Play passes both values |
| Volume | The new volume at once. The gameplay click shares it, as today |
| Test | One accented click |
| The screen goes away | Nothing. A waiting tempo change is still sent, so the engine keeps playing the chosen tempo |
| Another window opens | Nothing. It shows the same choice |
| A chart opens or starts during the wait | Nothing. The waiting tempo change is not sent: a new start ends the wait, and so does another tempo in the engine |
| Tempo or time signature change while a chart plays | Nothing. The next Play passes both values |

The tempo is sent along with a signature change, not dropped, so the engine never plays another tempo than the one on screen. Both go through one stop and start, because the engine's setters restart the bar one by one, also in its combined `update` and `configure` calls, and the first restart can already have queued a click. Stopping also clears queued clicks. The button and pads may show the stopped state for a frame, which is accepted for this rare case.

The old screen also set up the engine when it appeared. That is no longer needed, because Play passes both values.

**The lit beat** is the engine's current beat while it runs, and none when it is stopped. So one pad at most can be lit. The screen observes the engine directly, which the ticket allows. Beats change without animation, so the light is never late.

The metronome keeps running when the player opens another tab of the dock, as today.

### Removed

- `MetronomeSettingsView`, `MetronomeButtonStyle` and `PracticeTipRow`, replaced by the new screen.
- `MetronomeComponent` and `BeatIndicatorState`, which only tests use.

## What the screen shows

**Tempo:** 60 to 200 BPM in whole steps, starting at 120, as today. The step buttons stop at the ends.

**Beat row:** tomato, sun, mint and sky, then again from tomato, so beat 5 is tomato like beat 1. The downbeat pad is larger and every pad has its number, so nothing depends on colour.

| Pad | Fill | Number | Edge |
|---|---|---|---|
| Lit | The full candy colour | `textOnCandy` | `outline`, then a ring in the `card` colour inside it: 5pt, or 3pt in rows whose normal pads are smaller than 70pt. Shifted into its shadow like a pressed button |
| Not lit | The pad tint: 30% colour in Light, 50% in Dark | `ink` | `outline`, with the small hard shadow |

The pad tint is stronger than the tint of song cards (16% and 22%). Both strengths live in `ToyboxThemeHex` as two named cases, card and pad, so no view chooses numbers per mode. With these roles every number has a contrast of at least 3.6:1. The limit for text of this size is 3:1. The outline does not reach 3:1 on the Dark tints, as on the board. That is accepted, because pads are not controls and the number carries the meaning.

**Play/Stop:** one 84pt ink button (72pt in the short arrangement) with the board's 6pt hard shadow. Play when stopped, stop when running.

**Confetti:** the existing component with its own shapes and places, not the board's eight pieces.

VoiceOver: "120 BPM", "Slower by 10 BPM" (and so on), "Tempo", "Volume, 70 percent", "Play one test click", "Play" or "Stop". Each pad reads its number, with "downbeat" or "playing" where it applies. Icon-only buttons get a tooltip on macOS.

## Layout

"Height" is the space above the dock.

| Arrangement | When | Difference |
|---|---|---|
| Regular | 800pt or wider, and at least 680pt high | The board |
| Short | 800pt or wider, and less high | Compact header at the left edge, smaller number and pads, Play/Stop to the left of the pads |
| Narrow | Below 800pt | One column: volume under the time signature, step buttons under the number. Step buttons and pads shrink to fit the card |

- The card is at most 900 × 640pt and centred. In the narrow arrangement it fills the width.
- Confetti shows from 1100pt. From there the card is `0.76 × width − 68` wide, up to 900pt, which leaves at least 8pt between the card's shadow and the nearest shape. That gives the board's 900pt at 1280, and about 840pt on an 11-inch iPad.
- When the content does not fit, the whole screen scrolls.
- Text grows with the system setting up to xxxLarge. Beyond that the top row would get wider than the card. The tempo number and the pad numbers keep their size, because they are already large. They use `RubikFont` directly, since the `ToyboxType` roles always scale.

## Key trade-offs

- **A tempo change is heard about a tenth of a second late,** in exchange for a slider without a burst of clicks. The beat still restarts once per change, because that is how the engine works.
- **A third arrangement for short windows.** It costs one more layout, but without it the main button is hidden in the app's default Mac window. The iPad mini in landscape uses it too.
- **A chart that plays in another iPad window shares the engine.** The Metronome screen then shows Stop, and Stop ends the chart's click, as on the old screen. Tempo and time signature changes do not reach the chart, because its playhead follows the engine's clock. They apply from the next Play. Separating the two fully needs a change to the engine.
- **Existing confetti and slider looks win over the board** where they differ in detail, so the app has one version of each.
