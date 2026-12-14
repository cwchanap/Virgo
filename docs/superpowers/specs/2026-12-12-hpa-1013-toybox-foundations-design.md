# HPA-1013 — Toybox foundations: design specification

Date: 2026-12-12  
Status: Implemented (pending final acceptance)  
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

Add a small parallel `Virgo/design/Toybox/` namespace (ordinary Swift types, not a module/package) and `Virgo/components/Toybox/` for shared SwiftUI views. Proposed names: `ToyboxTheme`, `ToyboxCandy`, `ToyboxType`, `ToyboxMetrics`, `ToyboxSongTint`, `.toyboxSurface()`. Follow repository casing and SwiftLint limits. Reuse `Color(hex:)` and current font-registration machinery. No conversion layer from VirgoTheme.

`ToyboxTheme` exposes static `light` and `dark` semantic values and a pure `resolve(_ scheme: ColorScheme)` function. Components read `@Environment(\.colorScheme)` and derive the theme directly; `.toyboxSurface()` is only a background fill resolved from the same environment. There is no second theme environment key, scope injection, stored duplicate Appearance or fixed-world override. The existing `AppearanceMode` preference already drives the effective scheme. This avoids the self-injection problem documented in `MainMenuView` and the need for every sheet/popover to install an extra theme key. Previews explicitly set `.environment(\.colorScheme, ...)`; hosted raster tests must also set the corresponding native `NSAppearance` on the hosting view before layout so AppKit-backed controls and SwiftUI agree (see verification). Preserve `\.theme` and fixed-world Engraved behavior for existing callers. Neither `MainMenuView` nor `VirgoApp` changes here.

### Semantic palette (sRGB)

| Role | Light | Dark |
|---|---|---|
| ground | #EFE9FF | #1D182B |
| card | #FFFFFF | #2C2542 |
| primary text / ink | #17131F | #F7F3FF |
| muted text | #4A4458 | #CBC2E2 |
| outline | #17131F | #7D72A3 |
| unavailable dashed outline | #7F7890 | #7D72A3 |
| hard shadow | #17131F | #0B0911 |
| selected fill | #17131F | #F7F3FF |
| selected text | #FFFFFF | #17131F |
| neutral chip | #E4DBFB | #3B3258 |
| text on candy | #17131F | #17131F |
| progress / celebration | #B79CFF | #B79CFF |
| alert / conflict | #FF94CE | #FF94CE |

Use a small `ToyboxCandy: CaseIterable` enum with explicit stable order tomato #FF6B4A, mint #35D6AE, sun #FFD23F, sky #6BB2FF, pink #FF94CE, grape #B79CFF (never reorder for display). Map the existing `TimingAccuracy` enum (`Virgo/utilities/InputManager.swift`) exhaustively in a design-layer extension `toyboxColor`: Perfect=mint, Great=sky, Good=sun, Miss=tomato; labels always state the judgment. Do not introduce a duplicate judgment enum. On gameplay/results these colors signal judgments except explicitly prescribed song-identity accents/stickers; never use judgment hue as a selected/control state. Candy fill always uses dark text even in Dark. Dashed unavailable outlines use the explicit role above, verified against the light and dark Songs difficulty pads; they do not use the selected role. Dark swatches must not simply invert the whole palette. Centralize actual component-specific exceptions (e.g. outlined slider track/badge, dark sticker) rather than imposing one global border on flat labels.

### Typography and shape

Bundle one upstream Rubik variable TTF supporting wght 500/700/800/900 plus upstream OFL notice from [Google Fonts Rubik](https://github.com/google/fonts/tree/main/ofl/rubik). Record source revision in the license/readme, bundle and register at build/runtime (no remote fetching at launch). Resolve the font-weight strategy **before** implementing typography or any component (plan step 1). Verify actual registered family/PostScript name and the single `wght` variation axis spans 500/700/800/900. First test the existing `.custom(...).weight(...)` approach with `.medium/.bold/.heavy/.black`: render identical Rubik text at a fixed sufficiently large point size on the same background with `rasterizeView` and compare dark-ink counts via `RasterBitmap.count(where:)`; all four must be distinct and strictly increasing. Also verify the font/axis, not just a raster of a possibly substituted system font. If the SwiftUI path fails, use one small CoreText variable-axis helper bridged directly to SwiftUI via `Font(ctFont)` (shared macOS/iPadOS code, not `NSFont`) and rerun the weight probe, verifying explicit axis values. Record the chosen path and actual test evidence here before building `ToyboxType`. Keep the probe as a regression test; the native runtime result is not known at planning time. Do not introduce four font files or guess suffix names. Use tabular numeral treatment for values. Baseline semantic roles: 44/900 display (-.02em tracking), 21/800 card title, 15/500 body, 40/900 large score, 12/800 uppercase label (.07em tracking), 16/800 button; component variants use actual mockup inline styles (e.g. stat labels 10/800). Map logical CSS px to SwiftUI points for comparable view sizes; do not convert based on Retina scale.

One design-owned outlined-slab modifier (proposed `.toyboxSlab(...)`) owns the rounded fill, inset outline, hard offset shadow and optional pressed shift. Button styles use the same modifier with their pressed state; cards use it without press behavior. A small explicit radius/stroke/shadow parameter set handles real mockup variants, not a generic style registry. Core shapes: 3pt inside outline (use inset stroke as appropriate), card radius 26, small card/empty radius 22, common pill 48 high/radius 24, segmented shell radius 28 with 4pt inset and gap, 44-high segment/radius 22. Card hard offset (6,6); small (4,4); sheet (10,10), no blur. Use exceptions from the relevant mockup (confirm dialog 440 wide, 28 radius, 8 offset; slider track 2.5pt/18 high, knob 30 with 2pt shadow; flat pieces have no outline). Pressed shadowed control moves into its existing shadow footprint and removes shadow, without altering parent layout or target; non-shadowed controls get simple feedback. Tilt decorative stickers only (1–3 degrees). Minimum interactive target 44pt independent of decorative dimensions. Keep the outlined/flat distinction; do not turn every status into a button.

**Verified font path (Task 1 spike evidence, 2026-12-13, macOS host):** bundled `ofl/rubik/Rubik[wght].ttf` from Google Fonts upstream commit `e09ebe46ba39be6077deb3fe9a866fce278bb9f8` as `Virgo/Resources/Fonts/Rubik-Variable.ttf` (license verbatim in `Rubik-OFL.txt` with provenance note). Registered family name is `"Rubik"`; the variable font's default-instance PostScript name is `Rubik-Light_Regular` (Google Fonts build defaults to wght 300); a single `'wght'` axis (`0x77676874`) spans min 300 / max 900, covering 500/700/800/900. The SwiftUI `.custom("Rubik", size: 64).weight(...)` path FAILED the ink probe: `Font.Weight.black` collapsed to the `.heavy` instance — identical ink counts at 800 and 900 (10069 / 12391 / 13976 / 13976 for 500/700/800/900). The CoreText helper `RubikFont.ctFont(weight:size:)` (`Virgo/design/Toybox/RubikFont.swift`, `CTFontDescriptorCreateCopyWithVariation` on `'wght'`, bridged via `Font(ctFont)`) PASSED: ink counts 10069 / 12391 / 13976 / 15694 — strictly increasing, zero 1px-border ink, explicit `CTFontCopyVariation` wght == requested value. Toybox typography must build on the CoreText path (`RubikFont.font(weight:size:)`), not `.custom(...).weight(...)`. Regression coverage: `VirgoTests/FontRegistrationTests.swift` (bundle + axis + idempotency) and the `RubikWeightRasterProbeTests` probe ("VIRGO 128 BPM", 64pt, black on white, 640×120 frame, ink = r<128 ∧ g<128 ∧ b<128 ∧ a>128).

### Shared views and contracts

Views use plain values, bindings and callbacks; they never fetch songs, query SwiftData, manage playback, persist settings or perform delete/download. Use native SwiftUI Button/Toggle/Slider semantics where compatible with the reference, or equivalent accessible control semantics and keyboard/adjustable actions where custom drawing is needed. Caller owns localization, labels, identifiers, selection and business state. Keep disabled state inert. No decorative hit regions or nested buttons; ensure preview controls are independent.

| Component family | Contract and visual states |
|---|---|
| Ink pill, outline button, round icon button, destructive text | ButtonStyle / view as appropriate. Primary 48pt, outline white/card in light and night card in dark; optional leading system icon; disabled/pressed, accessible icon label. Destructive action requests the shared confirmation presentation described below, never directly performs a delete. |
| Segmented, slider, toggle | Typed selection binding, value/range/step binding and boolean binding respectively. Selected ink inversion, unselected outline/no fill, grape slider fill; native/keyboard/VoiceOver adjustment and accessible value. No domain-specific settings. |
| Card, flat chip, status label, alert bar, confirm dialog, empty-state card | Composable card label/content; flat chips (typically 32pt radius 11) and status labels without border; pink alert with warning icon, title/body/optional action; confirm dialog card and shared presentation modifier (see below). Empty card icon/title/body/optional action; source from states boards. Caller owns business effects and presentation binding; the confirmation modifier owns modality and dismissal. |
| Drum ring / preview badge | Value-only BPM, tint and size variant (84 outer/53 inner; 56/35 compact), optional preview control with explicit idle/playing/disabled and accessible action label. Compact noninteractive ring; preview badge reflects caller state; no audio calls. |
| Difficulty pads | Use existing `Difficulty` (`Virgo/constants/Drum.swift`, `CaseIterable` and `sortOrder`) for availability and optional level values; four fixed E/M/H/EX positions, no parallel enum. Flat tint for present, missing dashed 38×38 radius 11, missing disabled; availability semantic label. Level shown where the caller provides it. Noninteractive summary pads vs actual interactive selection (44pt min); no chart model reads. |
| Sticker, stat tile, progress | Sticker supports prescribed VIRGO sun (52×variable, radius16, -3°) and grape celebration, actual tilt/size from reference; combo break can be outline/no shadow per reference. Flat stat tile (60 high/radius16, numeric value and label); progress uses clamped 0...1 value, grape fill, accessibility value, no network or timers. |
| Screen header | VIRGO sticker and title, full/narrow spacing/size from reference; no dock, search or feature actions. |
| List + detail frame and selectable row | Reusable layout container + row label, selection controlled by caller. At wide layout (1280 board, Scores left column 392pt + 26 gap; Settings uses its own list width), list and detail visible. At 520 board width, show list then detail with Back using a local presentation switch (see below), not a nested navigation stack. Use available content width, not device idiom. Shared breakpoint 800pt; 520 and 1280 mockup sizes are mandatory. Simple content slots; the list builder receives an explicit selection/activation closure (see below). No global router or score/settings model dependency. |

### Confirmation presentation

Provide one `.toyboxConfirmation(isPresented:title:message:confirmLabel:cancelLabel:isConfirmDisabled:onConfirm:)` modifier and a reusable confirmation card for previews/hosted rendering. `cancelLabel: String = "Cancel"` and `isConfirmDisabled: Bool = false` are defaulted parameters; forward both to the card, preserving caller-supplied localized labels. Caller sets the binding when requesting an action and owns the confirmed effect. The modifier starts with native `.sheet` for modality, focus and dismissal, with an explicit Cancel button and `.keyboardShortcut(.cancelAction)`; match the HPA-1017 state mockup (including explicit destructive wording). Disable the confirm control when `isConfirmDisabled` is true and check the current disabled value inside the action guard as well as the per-presentation duplicate-invocation guard. A disabled confirmation neither dismisses nor invokes the callback; Cancel remains enabled. On valid confirmation dismiss before invoking the callback. Cancel, Esc and system dismissal do not run the callback; re-presenting allows a new confirmation. Use native sheet chrome if it can match the design; only if a demonstrated mismatch requires a local overlay, ensure it actually blocks background interaction, manages focus/dismissal and exposes modal accessibility (a trait alone is insufficient). Do not add a general dialog manager. Preview the actual card; native presentation/keyboard E2E is exercised when it is first used in HPA-1017 and reused in Settings (HPA-1024/1025 as applicable).

### List/detail presentation

Settings and Library already use navigation stacks (`ContentView.swift`, `LibraryView.swift`). The container must not create its own stack, push onto the parent's stack or use `NavigationSplitView` collapse behavior. Own just `@State private var showsDetail = false` for presentation, while the caller's selection binding remains the single selected identity. A pure `mode(width:showsDetail:)` returns `.split` at width >= 800, otherwise `.detail` when `showsDetail` is true and `.list` when false. The list builder takes an explicit activation closure, e.g. `list: (_ select: @escaping (Selection) -> Void) -> ListContent`. Each row button calls this closure on every activation; the container writes the caller's selection binding and sets `showsDetail = true` even when the selected identity is unchanged. Do not infer activation via `onChange(of: selection)`. Back sets only `showsDetail = false`. Wide row activation uses the same closure, so narrowing after that selection reveals the same detail. Resizing never resets either state or changes selection; if wide is entered from the list-only state, narrowing again returns to the list until a row is activated. An initial caller selection can populate the wide detail without auto-pushing a narrow list; no selection uses the caller's empty-detail content (do not show an invalid detail). Use the local content swap for the push-like presentation with Back; no animation beyond existing selection feedback is required. Test pure mode decisions at 520/799/800/1280 and both `showsDetail` states, plus the actual shared activation/Back contract at the component seam: narrow list with selection A → activate A → detail → Back (selection still A) → activate A again → detail. Initial selection alone never pushes; activating B updates selection. Reuse the production handler in the focused test rather than reimplementing its state transitions in the test. Consumer-owned deep links, scroll/search state and end-to-end narrow navigation belong to HPA-1023/1024.

Use existing platform symbols (or small programmatic SwiftUI shapes where needed) rather than invent new art. No app icon or new asset generation.

### Stable song tint

`Song` and `ServerSong` live in `Virgo/models/DrumTrack.swift`. The catalog has `ServerSong.songId`; both production creation paths persist that same ID as `Song.serverSongId` (`ServerSongDownloader.swift:91–99`, `LocalDTXFixtureImporter.swift:89–97`). ID-less `Song.sampleData` is seeded under `-UITesting` only (`ContentStartupPolicy.swift`, `ContentView.swift`). Pass the existing ID unchanged into `ToyboxSongTint.candy(for: String?)`; views consume the resolved candy, not models. No model fields, persisted tint, `PersistentIdentifier` fallback, title/artist fallback, randomized Swift `hashValue`, or index-derived colors. Nil maps to fixed `.sun` for ID-less fixtures; any future local-import feature defines its identity when it ships.

Deterministic mapping: SHA-256 (CryptoKit already used in repo) over the non-nil ID's exact UTF-8 bytes, first digest byte modulo six, explicit immutable order [tomato, mint, sun, sky, pink, grape] from the foundations board. Stable across processes, schemes and screens; collisions between distinct IDs are expected. Fixed literal ID-to-candy test vectors (including Unicode and nil, expected constants rather than recomputing the implementation) establish cross-launch determinism by construction. A catalog row and imported song with the same ID use exactly the same mapping. No persisted-store or two-process probe; do not touch the existing persistence-key helper or score/practice semantics.

## Verification and rollout

Use small DEBUG-only gallery sections shared by named SwiftUI previews and hosted Swift Testing suites, introduced with the theme and extended in the same commit as each component family. No gallery launch path, new XCUI gallery suite, runtime argument or production root changes. Render the real shared views at reference dimensions in both modes using existing `rasterizeHostedView` and inspect actual PNGs via MCP-run tests. Add optional `outputURL: URL? = nil` and `colorScheme: ColorScheme? = nil` parameters to that test helper; if a scheme is supplied, set the SwiftUI root environment and the hosting view's `appearance` to matching `.aqua`/`.darkAqua` before layout and capture, without changing global app appearance or existing nil-argument behavior. Encode PNG from the same hosted capture. `hostedAccessibilityLabels` checks exposed labels. Existing `VirgoUITests` run via XcodeBuildMCP is the app-level E2E regression gate. New real-input E2E checks (keyboard/VoiceOver interactions, actual confirmation dismissal, screen navigation) run via MCP in the consuming screen tickets when those flows ship; foundation tests cover pure state contracts and hosted render/accessibility. No human approval, pixel-exact display screenshot gate, or second platform E2E. See plan for evidence; subsequent tickets consume components, and only HPA-1070 removes Engraved.

## Risks and mitigations

- SwiftUI custom weight may not drive the variable axis: prove the path before type roles/components, use explicit CoreText axis only if needed.
- Theme scope omissions: eliminated by reading the effective system environment directly; test both schemes and keep old root unchanged.
- Native sheet chrome and actual keyboard/accessibility modality: start native, compare card/presentation to reference when integrated; local overlay only on demonstrated need, with explicit modal behavior.
- Width transitions: pure mode function and one local presentation bit, no nested or parent-stack routing; explicit activation (including unchanged selection) and tests for resize boundary and Back/re-select.
- Hosted appearance and color-managed image differences: set both SwiftUI scheme and matching native hosting-view appearance for each render, verify exact semantic role values independently, and compare hosted output to reference visually at logical size without raw display-RGB or whole-image exactness requirements.

## Implementation notes: mockup exceptions & Dark extrapolations

Verified during implementation (Tasks 1–8). The foundations board is light-only; the components below intentionally deviate from the generic foundations values per their own mockups, and every light-only state (disabled controls, alert bar, confirmation dialog, empty-state cards, celebration/best stickers, narrow list/detail) resolves through the role-based Dark extrapolation.

### Mockup exceptions (centralized in components)

- Confirmation card (`ToyboxConfirmationCard`): 440pt max width, 28pt radius, 8pt hard offset shadow (vs the standard 26pt/6pt card) — `ToyboxMetrics.confirmCardWidth` / `confirmCardRadius` / `confirmShadow`.
- Slider (`ToyboxSlider`): 18pt track with 2.5pt outline, 30pt circular knob with 3pt outline and 2pt hard shadow; compact progress bar 16pt high with 2.5pt outline vs regular 22pt/3pt.
- Drum ring (`ToyboxDrumRing`): the inner drum head stays white `#FFFFFF` with `#17131F` ink in both Light and Dark per the dark Songs mockup, while its outline uses `theme.outline` (`#7D72A3` in Dark); the preview badge uses a 2.5pt outline.
- Dashed unavailable outline (`ToyboxMetrics.dashedOutlineWidth = 2`, dash pattern `[6, 5]`) uses `#7F7890` in Light and `#7D72A3` in Dark.
- Flat unbordered pieces (`ToyboxChip`, `ToyboxStatusLabel`, `ToyboxStatTile`, `ToyboxJudgmentBadge`, present `ToyboxDifficultyPads`, `ToyboxEmptyStateCard` icon badge) have no outline and no shadow.
- Combo break sticker (`ToyboxSticker.combo(count:isBroken: true)`) uses `theme.card` fill, 3pt outline, 0 shadow, and 0° tilt per the Gameplay mockup.

### Role-based Dark extrapolations for light-only states

- All card/control surfaces resolve through `ToyboxTheme.dark`: `#1D182B` ground, `#2C2542` card, `#F7F3FF` ink, `#CBC2E2` muted, `#7D72A3` outline & unavailable dashed outline, `#0B0911` hard shadow, `#F7F3FF`/`#17131F` inverted selected, `#3B3258` neutral chip.
- All candy fills (`ToyboxCandy`, pink `#FF94CE` alert, grape `#B79CFF` progress/celebration, sun `#FFD23F` VIRGO/best stickers, judgment fills) keep `#17131F` (`textOnCandy`) dark ink in Dark mode.

### Final review wave corrections (2026-12)

- **Circular capsule outlines:** every slab outline (`ToyboxSlabModifier`) and the slider/progress tracks use true circular geometry (`RoundedRectangle(..., style: .circular)` / `Capsule(style: .circular)`). The default `.continuous` squircle at radius == height/2 bulges past the straight edges under `.strokeBorder`, painting square tab protrusions on pills, toggles, knobs, round buttons, the segmented shell and progress bars. The corner-region silhouette tests in `ToyboxActionsTests` pin this.
- **Slider keyboard adjustment:** the slider is focusable and handles left/down (decrement) and right/up (increment) via the same lower-bound-anchored grid math as VoiceOver (`0...10` with step 6 walks `0 → 6 → 10` and back; off-grid values land on the nearest grid point beyond them).
- **Progress divider:** a partial `ToyboxProgressBar` fill draws a `theme.outline` divider (3pt regular / 2.5pt compact) at the fill's trailing edge, straight through the track interior; 0 and 1 draw no divider.
- **Empty-state cards:** 3pt outline, 22pt radius, NO hard shadow, matching the states boards.
- **Selectable rows:** 6pt vertical padding + 68pt minimum yield exactly 68pt rows; pressing shifts a selected row into its 4pt shadow footprint (zero parent reflow) and tints an unselected row with `theme.neutralChip`. Scores rows carry the 48/30 row drum ring and a 15/800 tabular best score; Settings rows carry flat 44×44 candy squares with trailing chevrons (320pt list column).
- **`.toyboxSurface()` is background-only:** no inherited foreground; every text sets its own semantic ink/muted role.
- **Gallery spacing:** swatches are real slabs (18pt radius, 4pt shadow) with >= 12pt clearance before captions; confirmation tiles use 16pt caption clearance so the 8pt shadow never touches text.
