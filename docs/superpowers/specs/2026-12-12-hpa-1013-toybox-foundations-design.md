# HPA-1013 — Toybox foundations: design specification

Date: 2026-12-12  
Status: Proposed for implementation  
Issue: [HPA-1013](https://linear.app/cwchanap/issue/HPA-1013/ui-toybox-foundations-theme-rubik-and-shared-components) · [HPA-1012 roadmap](https://linear.app/cwchanap/issue/HPA-1012/roadmap-toybox-ui-redesign-for-the-whole-app)  
Companion: [Implementation plan](../plans/2026-12-12-hpa-1013-toybox-foundations.md)  
Baseline: main at `91f3d77026d2843b70c2b80de83a40228441fa45`.

## Objective and boundaries

Ship the shared native SwiftUI foundation for the approved Toybox redesign, not a redesigned production screen. One implementation PR (continue this draft). The roadmap explicitly permits temporary coexistence with Engraved. No runtime theme-generation selector, legacy adapters, new dependencies, database migration, navigation framework, audio changes, scoring changes, notation changes, or app icon/SFX work. HPA-1014 owns the dock; HPA-1070 removes old design files and fonts once the screen migration is complete. HPA-1071 is a separate art task.

## Reference contract

Download HTML from the **Resources** section of the following Linear issues, not expired signed URLs. Inline styles define exact component values; screenshots are the composition reference. References were inspected while planning. The foundations board is light-only; use the dark examples in Songs, Gameplay and Scores to resolve dark roles and apply those same roles to light-only states. Ignore HTML links and outer document background; these are static visual references, not working apps.

| Reference | Coverage |
|---|---|
| HPA-1013 `toybox-01-foundations.html` | Palette, type, shapes, controls, song pieces, judgment colors |
| [HPA-1014](https://linear.app/cwchanap/issue/HPA-1014/ui-app-shell-start-screen-and-floating-dock) `toybox-02-app-shell.html` | VIRGO sticker/header sizing (not dock or start layout) |
| [HPA-1015](https://linear.app/cwchanap/issue/HPA-1015/ui-songs-downloaded-grid-search-and-empty-states) `toybox-03-songs.html` | Dark controls, ring, pads, downloaded/search empty states |
| [HPA-1016](https://linear.app/cwchanap/issue/HPA-1016/ui-songs-server-catalog-rows-and-download-states) `toybox-04-server-catalog.html` | Progress, alert and status states |
| [HPA-1017](https://linear.app/cwchanap/issue/HPA-1017/ui-song-sheet-choose-difficulty-scores-link-and-delete) `toybox-05-song-sheet.html` | Shared destructive action and delete-confirm states board |
| [HPA-1018](https://linear.app/cwchanap/issue/HPA-1018/ui-gameplay-header-transport-bar-and-notation-that-follows-light-and) `toybox-06-gameplay.html` | Light/dark stat tiles, combo, transport progress and alerts; not gameplay |
| [HPA-1021](https://linear.app/cwchanap/issue/HPA-1021/ui-session-results-timing-split-slowed-run-and-not-saved-states) `toybox-07-results.html` | New high score sticker, warning/empty states |
| [HPA-1023](https://linear.app/cwchanap/issue/HPA-1023/ui-scores-replace-library-with-score-history) `toybox-09-scores.html` | Light/dark wide frame, selected row, 520pt narrow flow, best sticker |
| [HPA-1024](https://linear.app/cwchanap/issue/HPA-1024/ui-settings-list-plus-detail-appearance-and-drum-notation) `toybox-10-settings.html` | Shared frame and Settings row variants |

## Current code and migration seam

- `Virgo/design/Theme.swift` exposes `VirgoTheme`, `SurfaceWorld`, `\.theme`, `.appSurface()` and `.appThemeRoot()`; fixed-world gameplay/results still use `Palette`. Keep them untouched.
- `AppearanceMode.swift` already maps the persisted `appearanceMode` to a preferred SwiftUI color scheme. `MainMenuView.body` applies that preference and resolves its own Engraved theme. Preserve this single appearance setting and the existing override/System semantics.
- `VirgoApp.init` calls `AppFonts.registerAll()`. The font registrar scans bundled TTFs and falls back to loaded bundles. `Typography.swift` and `AppFontFamily` describe the old families. Preserve old font resolution; add Rubik to the same registration path.
- `Virgo/components/EngravedButtonStyles.swift`, `SongCard.swift`, `DifficultyPips.swift`, `TempoMark.swift` and the other existing components remain owned by Engraved callers.
- `VirgoApp.rootView` and the WindowGroup content type must not change: macOS restoration can otherwise leave the app with no window. No changes to the gameplay preparation path or DrumNotation package.

## Design architecture

Add a small parallel `Virgo/design/Toybox/` namespace (ordinary Swift types, not a module/package) and `Virgo/components/Toybox/` for shared SwiftUI views. Proposed names: `ToyboxTheme`, `ToyboxType`, `ToyboxMetrics`, `ToyboxSongTint`, `\.toyboxTheme`, `.toyboxSurface()`. Follow repository casing and SwiftLint limits. Reuse `Color(hex:)` and current font-registration machinery. No conversion layer from VirgoTheme.

Resolve the Toybox theme from the effective `ColorScheme` in an outer view/modifier and inject it into descendants. The theme key is separate from `\.theme`. A component reads semantic roles via its environment; no global singleton or stored duplicate Appearance. Keep the theme injection outside the component that reads it: a modifier on a view's body output only affects descendants, not that view's own environment. A migrated screen will opt in by wrapping its content in the Toybox scope inside the existing appearance preference; presented content must inherit or explicitly establish the same scope. Previews supply explicit scheme/role fixtures. Engraved screens are not wrapped in Toybox in this ticket.

### Semantic palette (sRGB)

| Role | Light | Dark |
|---|---|---|
| ground | #EFE9FF | #1D182B |
| card | #FFFFFF | #2C2542 |
| primary text / ink | #17131F | #F7F3FF |
| muted text | #4A4458 | #CBC2E2 |
| outline | #17131F | #7D72A3 |
| hard shadow | #17131F | #0B0911 |
| selected fill | #17131F | #F7F3FF |
| selected text | #FFFFFF | #17131F |
| neutral chip | #E4DBFB | #3B3258 |
| text on candy | #17131F | #17131F |
| progress / celebration | #B79CFF | #B79CFF |
| alert / conflict | #FF94CE | #FF94CE |

Unchanged candy colors: tomato #FF6B4A, mint #35D6AE, sun #FFD23F, sky #6BB2FF, pink #FF94CE, grape #B79CFF. Judgment mapping: Perfect=mint, Great=sky, Good=sun, Miss=tomato; labels always state the judgment. On gameplay/results these colors signal judgments except explicitly prescribed song-identity accents/stickers; never use judgment hue as a selected/control state. Candy fill always uses dark text even in Dark. Dashed unavailable outlines use mockup muted outline (e.g. #7F7890 light; derive dark from dark unavailable examples, not the selected role). Dark swatches must not simply invert the whole palette. Centralize actual component-specific exceptions (e.g. outlined slider track/badge, dark sticker) rather than imposing one global border on flat labels.

### Typography and shape

Bundle one upstream Rubik variable TTF supporting wght 500/700/800/900 plus upstream OFL notice from [Google Fonts Rubik](https://github.com/google/fonts/tree/main/ofl/rubik). Record source revision in the license/readme, bundle and register at build/runtime (no remote fetching at launch). Verify actual family/PostScript and variation axes via CoreText in app and hosted tests. Prefer existing SwiftUI custom-font weight path only if it resolves genuine distinct weights; if not, use one small CoreText variable-axis helper and SwiftUI Font bridging. Do not introduce four font files or guess suffix names. Use tabular numeral treatment for values. Baseline semantic roles: 44/900 display (-.02em tracking), 21/800 card title, 15/500 body, 40/900 large score, 12/800 uppercase label (.07em tracking), 16/800 button; component variants use actual mockup inline styles (e.g. stat labels 10/800). Map logical CSS px to SwiftUI points for comparable view sizes; do not convert based on Retina scale.

Core shapes: 3pt inside outline (use inset stroke as appropriate), card radius 26, small card/empty radius 22, common pill 48 high/radius 24, segmented shell radius 28 with 4pt inset and gap, 44-high segment/radius 22. Card hard offset (6,6); small (4,4); sheet (10,10), no blur. Use exceptions from the relevant mockup (confirm dialog 440 wide, 28 radius, 8 offset; slider track 2.5pt/18 high, knob 30 with 2pt shadow; flat pieces have no outline). Pressed shadowed control moves into its existing shadow footprint and removes shadow, without altering parent layout or target; non-shadowed controls get simple feedback. Tilt decorative stickers only (1–3 degrees). Minimum interactive target 44pt independent of decorative dimensions. Keep the outlined/flat distinction; do not turn every status into a button.

### Shared views and contracts

Views use plain values, bindings and callbacks; they never fetch songs, query SwiftData, manage playback, persist settings or perform delete/download. Use native SwiftUI Button/Toggle/Slider semantics where compatible with the reference, or equivalent accessible control semantics and keyboard/adjustable actions where custom drawing is needed. Caller owns localization, labels, identifiers, selection and business state. Keep disabled state inert. No decorative hit regions or nested buttons; ensure preview controls are independent.

| Component family | Contract and visual states |
|---|---|
| Ink pill, outline button, round icon button, destructive text | ButtonStyle / view as appropriate. Primary 48pt, outline white/card in light and night card in dark; optional leading system icon; disabled/pressed, accessible icon label. Destructive action opens caller-owned confirmation, never directly performs a delete. |
| Segmented, slider, toggle | Typed selection binding, value/range/step binding and boolean binding respectively. Selected ink inversion, unselected outline/no fill, grape slider fill; native/keyboard/VoiceOver adjustment and accessible value. No domain-specific settings. |
| Card, flat chip, status label, alert bar, confirm dialog, empty-state card | Composable card label/content; flat chips (typically 32pt radius 11) and status labels without border; pink alert with warning icon, title/body/optional action; confirm dialog with explicit cancel/confirm callbacks, one confirmation only, Esc dismisses on Mac, cannot confirm when disabled. Empty card icon/title/body/optional action; source from states boards. Caller owns presentation and effects. |
| Drum ring / preview badge | Value-only BPM, tint and size variant (84 outer/53 inner; 56/35 compact), optional preview control with explicit idle/playing/disabled and accessible action label. Compact noninteractive ring; preview badge reflects caller state; no audio calls. |
| Difficulty pads | Four fixed E/M/H/EX positions; flat tint for present, missing dashed 38×38 radius 11, missing disabled; availability semantic label. Level shown where the caller provides it. Noninteractive summary pads vs actual interactive selection (44pt min); no chart model reads. |
| Sticker, stat tile, progress | Sticker supports prescribed VIRGO sun (52×variable, radius16, -3°) and grape celebration, actual tilt/size from reference; combo break can be outline/no shadow per reference. Flat stat tile (60 high/radius16, numeric value and label); progress uses clamped 0...1 value, grape fill, accessibility value, no network or timers. |
| Screen header | VIRGO sticker and title, full/narrow spacing/size from reference; no dock, search or feature actions. |
| List + detail frame and selectable row | Reusable layout container + row label, selection controlled by caller. At wide layout (1280 board, Scores left column 392pt + 26 gap; Settings uses its own list width), list and detail visible. At 520 board width, show list then push selected detail with Back. Use available content width, not device idiom, and standard SwiftUI navigation/presentation with one selection owner. Proposed shared breakpoint 800pt content width (verify available widths and avoid clipping; 520 and 1280 mockup sizes are mandatory). Use simple content slots; no new global router or dependency on score/settings models. Preserve selected item on resize; Back only changes presentation, not underlying selection. |

Use existing platform symbols (or small programmatic SwiftUI shapes where needed) rather than invent new art. No app icon or new asset generation.

### Stable song tint

`Song` and `ServerSong` live in `Virgo/models/DrumTrack.swift`. Server catalog has `songId`; downloaded and bundled DTX songs both persist that ID as `Song.serverSongId` (ServerSongDownloader / LocalDTXFixtureImporter). Use that exact UTF-8 identity on all surfaces; for a persisted local-only song without it, use existing `PersistentIdentifierPersistenceKey.canonicalKey(for:logPrefix:)` on its saved `persistentModelID`, namespaced as local so it cannot collide with catalog keys. Do not use temporary unsaved SwiftData IDs as durable keys; fixtures for real rendering are inserted and saved first. No new model fields; no title, artist, randomized Swift `hashValue`, per-view random, or palette based on list index.

Proposed deterministic mapping: SHA-256 (CryptoKit already used in repo) over the input ID's exact UTF-8 bytes, first digest byte modulo six, explicit immutable order [tomato, mint, sun, sky, pink, grape] from the foundations board. Stable across processes, schemes and screens; no expectation of unique colors for distinct songs. Separate identity extraction from the value-only tint helper so views receive the resolved tint and need no SwiftData relationships. Document that a deleted/recreated local-only row has a new identity. Verify known fixed vectors and two launches on same saved data. Do not rework the existing persistence-key helper or score/practice semantics.

## Verification and rollout

Use one interactive sample/gallery view as the shared source for named SwiftUI previews (Light/Dark; wide/narrow). It includes every component and state with sample local values and actions. To make it executable by MCP without migrating a production screen, expose the same gallery in DEBUG only behind an explicit UI-test launch argument plus existing `-UITesting` guard inside the existing MainMenuView body/descendant, never at WindowGroup root. No visible production entry, no release feature flag. Keep gallery fixtures and preview-specific code together. If normal appearance preference interferes with forced preview modes, control the fixture's appearance locally inside the gallery, plus verify normal root Light/Dark/System via existing UI tests. Existing AppFonts registration in the actual app still runs. See implementation plan for automated acceptance. Subsequent tickets consume the components; only HPA-1070 removes Engraved.