# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Virgo is a SwiftUI-based drum notation and metronome application for iPadOS and macOS. The app provides interactive drum track visualization with musical notation, metronome functionality, and gameplay-style views for practicing drum patterns.

- **SwiftUI + SwiftData**: Modern declarative UI with persistent storage
- **Supported platforms**: macOS 15.0+ and iPadOS via the iOS SDK
- **AVFoundation**: Audio engine for metronome and song preview playback
- **No iPhone target**: Do not add iPhone destinations, iPhone UI assumptions, or `TARGETED_DEVICE_FAMILY = "1,2"` back to the project. The app target should remain iPad-only for iOS-family builds (`TARGETED_DEVICE_FAMILY = 2`). Xcode build settings may still mention `iphoneos`/`iphonesimulator`; those SDK platform names are also used for iPad builds.

## Development Commands

### Build & Test (macOS target is sufficient for development)
```bash
# Build for macOS
xcodebuild -project Virgo.xcodeproj -scheme Virgo -destination 'platform=macOS' build

# Build for iPad simulator compatibility (use an available iPad simulator, never iPhone)
xcodebuild -project Virgo.xcodeproj -scheme Virgo \
  -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M4)' build

# Run all unit tests (CI format - recommended)
xcodebuild test \
  -project Virgo.xcodeproj \
  -scheme Virgo \
  -destination 'platform=macOS' \
  -configuration Debug \
  -only-testing:VirgoTests \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  -enableCodeCoverage YES \
  -destination-timeout 300 \
  -derivedDataPath ./DerivedData

# Run specific test class
xcodebuild -project Virgo.xcodeproj -scheme Virgo -destination 'platform=macOS' \
  -only-testing:VirgoTests/MetronomeEngineTests test

# Run specific test method
xcodebuild -project Virgo.xcodeproj -scheme Virgo -destination 'platform=macOS' \
  -only-testing:VirgoTests/DTXFileParserTests/testComplexDTXContent test
```

### Running Tests (preferred: XcodeBuildMCP, fallback: xcodebuild)

**Always disable parallel testing** — this machine does not have enough resources for concurrent test workers, and parallel `xcodebuild test` leaves orphaned clones in `~/Library/Developer/XCTestDevices` that accumulate to tens of GB.

**Preferred — via XcodeBuildMCP** (configured in Devin CLI):
1. Call `session_show_defaults` first to verify the active project/scheme/destination.
2. If defaults are unset, call `session_set_defaults` with `projectPath`, `scheme`, and `simulatorName` (or macOS destination as appropriate).
3. Run `test_sim` (iPad simulator) or `test_macos` (macOS) with `extraArgs: ["-parallel-testing-enabled", "NO"]` to disable cloning. `test_sim` must target an iPad simulator destination only — never an iPhone simulator.

**Fallback — direct xcodebuild** (when XcodeBuildMCP is unavailable):
```bash
xcodebuild test \
  -project Virgo.xcodeproj \
  -scheme Virgo \
  -destination 'platform=macOS' \
  -configuration Debug \
  -only-testing:VirgoTests \
  -parallel-testing-enabled NO \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  -enableCodeCoverage YES \
  -destination-timeout 300 \
  -derivedDataPath ./DerivedData
```

### Code Quality
```bash
swiftlint lint         # Manual lint
swiftlint lint --fix   # Auto-fix
```

### Initial Setup
```bash
./scripts/setup-git-hooks.sh   # Installs SwiftLint pre-commit hook
cp Virgo/Config/ServerEndpoints.env.example Virgo/Config/ServerEndpoints.env
```

`Virgo/Config/ServerEndpoints.env` supplies `GRAPHQL_ENDPOINT` and `R2_BASE_URL`. It is gitignored;
CI regenerates it from repository variables via `.github/scripts/generate-endpoints-env.sh`. When the
file is missing or `GRAPHQL_ENDPOINT` is empty/invalid, `ServerConfig` falls back to a local-dev
placeholder endpoint; audio downloads are skipped only when `R2_BASE_URL` is missing or invalid,
so a fresh checkout still builds and tests green.

`AGENTS.md` is a symlink to `CLAUDE.md` — edit `CLAUDE.md` only.

### SwiftLint Size Limits (frequent refactor blockers)
- Line: 120 (warn) / 150 (error)
- Function body: 50 / 100 lines
- Type body: 300 / 600 lines
- File: 600 / 1000 lines

### CI
GitHub Actions: `.github/workflows/ci.yml` (macOS build + unit tests and both local packages' tests, plus a guard that rejects iPhone targeting), `ui-tests.yml` (macOS UI tests). The UI tests and the iPad simulator tests run on pushes to `main` and manual runs only, not on pull requests. The workflows use Xcode 26.6: `PianoScore`'s library needs Swift 6.3, so local builds need Xcode 26.4 or later. If simulator UI tests are added later, use iPad simulator destinations only.

## Architecture

### Data Model (SwiftData)
Seven `@Model` types, all registered in the `Schema` in `VirgoApp.swift`. Adding a model requires
adding it there too, or SwiftData will fault at runtime.

`models/DrumTrack.swift`:
- `Song`: Local track metadata (title, artist, BPM, time signature, duration, genre, bgmFilePath, previewFilePath)
- `Chart`: Difficulty-specific charts linked to songs
- `Note`: Individual drum notes (interval, type, measureNumber, measureOffset) plus normalized rhythm tick fields
- `ServerSong` / `ServerChart`: Server-based tracks with download/cache support

Other model files:
- `models/ChartControlEvent.swift`: non-note notation events (`stop`, `choke`, `damp`) with the same
  normalized tick fields as `Note`
- `models/ScoreRecord.swift`: one persisted row per completed gameplay run
- `models/RhythmMetadata.swift`: rhythm value types (not `@Model`) — the resolved/analyzed rhythm
  payloads that cross into layout. `Song+Fixtures.swift` holds sample data split out of `DrumTrack.swift`
  for the SwiftLint file-length limit.

### Metronome System (Three-Layer Architecture)
`MetronomeEngine` is the public facade that composes two internal engines:
- `MetronomeAudioEngine`: Implements `AudioDriverProtocol`, handles AVFoundation audio buffer playback and iOS audio session management
- `MetronomeTimingEngine`: Uses `DispatchSourceTimer` for nanosecond-precision beat scheduling; exposes `onBeat` callback and `@Published currentBeat`
- `MetronomeEngine`: Wires the two together, exposes `@Published` state for UI, handles haptic feedback (iOS). Accepts an `AudioDriverProtocol` in `init` for test injection.

### Rhythm & Notation Pipeline
The largest subsystem. DTX timing is normalized into an integer-tick timeline before it ever reaches
layout, so the stages must be understood in order:

1. `DTXRhythmParser` (`utilities/`): extracts measure-length ratios, time signatures, and diagnostics
   from raw DTX text
2. `RhythmTimelineBuilder`: turns notes + control events into `RhythmSourceEvent`s and picks a
   canonical `ticksPerWholeNote` (LCM-based) for the chart
3. `RhythmTimelineResolver`: assigns stable `RhythmEventID`s and resolves each event to a
   `RhythmEventPosition` (measureIndex / localTick / absoluteTick)
4. `RhythmBeatGroupBuilder` + `RhythmTimeline`: groups ticks into `RhythmBeatGroup`s per measure.
   `RhythmBeatGroupBuilder.count(...)` is the **single source of truth** for how many groups a measure
   materializes — both group construction and the timeline's pre-allocation bound route through it, so
   expanded layout measures cannot drift from the persisted timeline. Do not recompute it locally.
5. `NotationRhythmAnalyzer` (`layout/`): infers note durations, rests, and tuplets from tick spacing
6. `GameplayNotationPreparer.prepare` (`layout/`): the single preparation route. It expands
   trailing measures, projects the snapshot through `VirgoNotationProjection` into the local
   `DrumNotation` package's `ResolvedNotationInput`, runs `NotationEngraver`, and returns a
   closed `GameplayNotationPreparedState` — `.ready(EngravedNotation,
   GameplayNotationPresentation)` or `.failed(GameplayNotationPreparationFailure)`. The view
   model installs a `.ready` result atomically and `GameplaySheetMusicView` mounts the package
   `DrumNotationView` on it. Engraved sheets have no second style or geometry path; when no
   engraving is installed, the view still renders its legacy staff/bar/clef furniture via
   `GameplayLayout` as the fallback.

Notation rendering is split at the package boundary (`Packages/DrumNotation`): the package owns
reusable geometry and static painting — `ResolvedNotationInput` validation, `NotationFormatter`
(the sole horizontal/X authority), `StemTopologyBuilder`, `NotationEngraver`, immutable
`EngravedNotation`, and `DrumNotationView` painting over the vendored Bravura/SMuFL glyphs.
Virgo owns everything upstream and alongside: DTX import, rhythm analysis, the
`VirgoNotationProjection` projection (voice assignment, staff steps, suppression, tuplets),
`NotationLayoutStyle` → `NotationEngravingStyle` mapping, feel/warning annotations, gameplay
state, scrolling, the playhead, and localized VoiceOver copy. The production chain is:

`RhythmLayoutSnapshot → VirgoNotationProjection → ResolvedNotationInput → NotationEngraver →
EngravedNotation → DrumNotationView`

Normalized tick fields are persisted on `Note` and `ChartControlEvent` during current DTX import.
Virgo does not backfill older imported development rows after representation changes; reset/reseed
local development data instead. Runtime missing-metadata fallback remains separate from import-time
backfill. `RhythmMetronomeSchedule` derives the metronome schedule from the same timeline.

### Drum Tab Golden Coverage
`VirgoTests/Fixtures/DrumTabFixtureCatalog*.swift` holds 12 DTX fixtures driven through the real
import path by `DrumTabFixtureHarness` (`persistenceProjection()` + `setRhythmMetadata`, **not**
`toNotes`/`toControlEvents` — the latter leaves `rhythmMetadataState == .missing` and stamps control
ticks at each chip's native grid size). The harness's reported `engraved` is bound to the production
`GameplayNotationPreparer.prepare` result — its direct engraving seam survives only to expose
`resolvedInput` and must equal the prepared engraving. `EngravedNotationDigest` serializes the
result to text — a timeline/analyzer section plus the package engraving geometry with primitive Y
printed row-relative to staff centers — compared against `VirgoTests/Goldens/<fixture>.txt`.
There are 11 golden files; the twelfth catalog fixture (`tripletHooksAndStop`) backs
`GameplaySheetMusicGeometrySmokeTests` only.

Regenerate with `TEST_RUNNER_VIRGO_UPDATE_GOLDENS=1` (via `xcodebuild test` — `xcodebuild` forwards
only `TEST_RUNNER_`-prefixed variables into the spawned test host, stripping the prefix before exec;
the bare `VIRGO_UPDATE_GOLDENS=1` only works via an Xcode scheme's test-action environment). The run
always **fails** afterwards so CI cannot self-approve a regression. Review `git diff` before
committing. Golden lines starting with `#` are stripped before comparison, so `# SUSPECT: HPA-<id> …`
marks a golden that pins known-suspect output.

`RhythmLayoutSnapshotBuilder` (`Virgo/layout/`) is shared by `GameplayViewModel` and the harness on
purpose — a parallel copy in tests would let goldens pass while production rendering broke.

The fixture suites cover this: `DrumTabGoldenTests` (full-digest goldens per fixture),
`DrumTabRegressionInvariantTests` (geometric invariants — beam extent within member stems and within
the beat group, head-to-grid routing, simultaneous-column identity, painted-bounds containment),
`DrumTabRenderProbeTests` (differential `ImageRenderer` ink probe rasterizing the package
`DrumNotationView` over fixture engravings — it gates package ink inside package geometry only and
deliberately does not gate production's mounting of the view), and `DrumTabPlayheadAlignmentTests`
(playhead x and measure index against the rendered note columns). Production mounting is gated
separately by the `GameplaySheetMusic*` suites — raster differentials plus a hosted
accessibility-tree probe on the real `GameplaySheetMusicView`. The package's own geometry/render
tests live in `Packages/DrumNotation/Tests` and run via `swift test --package-path
Packages/DrumNotation`.

Do not add virtualization to notation rendering on speculation: HPA-584 produced no validated
interactive performance claim, so virtualization is not established as necessary.

### Piano Scores (`Packages/PianoScore`)
Reads one piano part from a MuseScore 3 or 4 file (`.mscz`/`.mscx`; MusicXML and MuseScore 1 and 2 are refused) and
draws its sheet. It is the **only** code that imports the `swift-sheet-music` library (pinned exact); app code
sees the package's own types: `PianoScoreDocument` → `PlayableScore` (played notes, bars, beats, tempo, length)
and `PianoSheet` (frames for systems, staves, bars and notes) drawn by `PianoSheetView`, in one ink colour.

Note rules, in `PlayableScoreBuilder` and in `PlaybackCopy` (the copy of the score the times come from): the
hand is the staff a note is printed on; a tied note counts once, though it is struck again when a jump or a
repeated bar reaches it with the key up (a tie from a grace or hidden note leaves the note it lands on judged,
unless a shown note of that hand started with the hidden one); the same key at the same moment is one note for
every hand printing it; repeats and endings are played out (a closed ending leaves out only its own bars, and a
tempo mark inside a repeat-closed ending lasts only to its end) and D.C./D.S. jumps ignored; grace notes are
listed but not judged; fermatas and breaths add no time; 8va is applied; a note or chord hidden in the file is
left out; a repeat-the-bar sign plays that bar again; a staff with a local time signature fills the same bar as
the other staff (MuseScore's `stretchN`/`stretchD`), though the library still draws such bars out of line;
the tempo and the time signature are the whole score's, also when written on a part that is left out.

Run its tests with `swift test --package-path Packages/PianoScore`; timings of the long score run only with
`PIANO_SCORE_TIMINGS=1 swift test -c release --package-path Packages/PianoScore --filter PerformanceTests`.
The debug-only `PianoScorePreview` shows two sample files from `Virgo/PreviewContent/` (left out of Release
builds by name through `EXCLUDED_SOURCE_FILE_NAMES`, so add any new sample's name there);
`PianoScorePreviewTests` writes its PNGs when `TEST_RUNNER_VIRGO_SCREENSHOT_DIR` is set. Nothing in the
shipping app uses the package yet.

### Gameplay Architecture
`GameplayView` delegates all state to `GameplayViewModel` (`@Observable @MainActor`), which is split
across `GameplayViewModel.swift` plus `+BGM`, `+Computations`, `+Playback`, `+SpeedControl`, and
`+VisualUpdates` extension files (SwiftLint type-body limits). The view model:
- Caches SwiftData relationships (`cachedNotes`, `cachedSong`) to avoid main-thread blocking
- Pre-computes layout data (`cachedDrumBeats`, `cachedMeasurePositions`, `cachedEngravedNotation`,
  `cachedNotationMeasuresByIndex`) to avoid per-frame recalculation
- Manages BGM (`AVAudioPlayer`) synchronized with metronome via `CFAbsoluteTime`
- Handles speed changes with trailing-edge debounce (100ms) to avoid slider jitter

`GameplayView+InputManagerDelegate.swift` and `GameplayView+Preview.swift` are extensions of the
view, not the view model.

### Services Layer
All services are `@MainActor` and live in `services/`:
- `PracticeSettingsService`: Speed control (0.25x–1.5x), per-chart persistence via `UserDefaults`
- `ScorePersistenceService`: SwiftData-backed per-chart scores (`ScoreRecord`). Keeps the 10 most
  recent attempts and tracks an all-time best from **full-speed runs only**

Per-chart `UserDefaults` keys (practice settings) are derived by `PersistentIdentifierPersistenceKey`
(`CryptoKit` SHA-256 over the SwiftData `PersistentIdentifier`) — the single place that keying lives.

`AudioPlaybackService` (song preview playback, FIFO cache of 10 `AVAudioPlayer` instances) lives in `utilities/` despite being a service.

### Catalog Layer (GraphQL)
The song catalog is fetched over GraphQL; the legacy REST configuration layer was removed.

- `SimfileDTO.swift` defines the `SimfileFetching` protocol and plain DTOs. **This is the seam** —
  `ApolloSimfileClient` is the only type that touches generated Apollo code, so the rest of the app
  never imports `Apollo`.
- `ServerConfig` resolves endpoints in precedence order: `UserDefaults` override (settings UI) →
  `EndpointDefaults` from the bundled `.env` → hard-coded local-dev fallback. No `r2BaseURL` means
  audio downloads are skipped rather than failed.
- Generated code lives in `Virgo/GraphQL/Generated/` and **is committed** (CI runs no codegen step).
  It is excluded from SwiftLint. To regenerate after editing `Virgo/GraphQL/Operations/*.graphql` or
  `Virgo/schema.graphql`, run the `apollo-ios-cli` binary from the SPM artifact directory against
  `apollo-codegen-config.json`; locate it with
  `find ~/Library/Developer/Xcode/DerivedData -name apollo-ios-cli -type f`.
- Partial GraphQL responses are preserved: `ApolloSimfileClient` only throws when `data` is absent,
  since field-level errors (e.g. one chart's `fileUrl`) can coexist with a valid payload.

### Server Song Management
`ServerSongService` is the public facade (coordinator) over four focused utilities under `utilities/`:
- `ServerSongDownloader`: Downloads DTX/audio files from the public R2 URLs in the catalog response
- `ServerSongFileManager`: Local file system operations for downloaded songs
- `ServerSongCache`: SwiftData-backed catalog cache; manual refresh validates a complete GraphQL snapshot, projects download status by exact `Song.serverSongId`, and replaces server cache metadata in one save. A vanished catalog ID never prunes local songs or audio.
- `ServerSongStatusManager`: Tracks download/delete state and syncs with SwiftData. Download completion reconciles status through the current cache/context rather than directly mutating a retained cache object.
- `DTXAPIClient`: now **only** a `FileDownloading` implementation (raw HTTP GET that reports the
  bytes received). It no longer does catalog access or server-URL configuration.

`ServerSongService` keeps one download state per `songId` (`downloadStates`) and the `notices`
the Songs screen shows. Byte progress lives in its own observable object, `SongDownloadProgress`,
which only the row's progress area observes, so a progress tick redraws nothing else: keep it out of
the service's `@Published` properties. An empty catalog refreshes once by itself when the Server list
first appears (`refreshCatalogIfEmpty()`); after that only the user refreshes it.

### Input System
- `InputManager`: Real-time MIDI and keyboard input; delegates hit events to `InputTimingMatcher`
- `InputTimingMatcher`: Pure value-type struct that maps raw hit timestamps to note positions and returns a `NoteMatchResult` (Perfect/Great/Good/Miss + timing error). Accuracy windows: Perfect ±25ms, Great ±50ms, Good ±100ms.
- `ScoreEngine`: Pure value-type scoring engine; owns combo multiplier tiers and per-hit scoring — no I/O or SwiftUI dependencies. `LiveScoreSnapshot` holds its values for the gameplay header, the saved attempt and `SessionResultsContent`
- `InputSettingsManager`: Configurable key/MIDI mappings persisted in `UserDefaults`. Every window has its own manager,
  so loading never writes, and each change goes on top of what is stored
- `KeyName`: The one owner of key names, for Settings and gameplay alike, and of their text on a chip. Renaming a key
  breaks stored mappings
- `InputMappingEditor`: What is going on in Settings > Input: nothing, one chip listening, or one conflict that asks
  before it moves a key or pad. It owns the key monitor

### MIDI Subsystem
- `MIDIDeviceRegistry`: Discovers and tracks connected CoreMIDI sources; implements `MIDISourceProviding` and `MIDISourceChangeListening` protocols
- `MIDIEventRouter`: Stateless struct that decodes raw `MIDIPacketBytes` into `MIDINoteEvent` values; handles running status and filters clock/sysex bytes
- `MIDILearnSession`: `@MainActor ObservableObject` that manages the MIDI learn capture flow (10s timeout). It saves a free pad and reports one that another drum has
- `MIDIHostTimeConverter`: Converts CoreMIDI host timestamps (`mach_absolute_time`) to `Date` for timing comparison
- `MIDIPreviewMonitor`: Passes incoming MIDI events to `InputMappingEditor`, and those of the chosen source to `MIDIDiagnosticsStore`
- `MIDIDiagnosticsStore`: `@MainActor ObservableObject` holding the last decoded `MIDIDiagnosticSnapshot` for the source bar in Settings

### Design System (`Virgo/design/`)
Two color "worlds" (`SurfaceWorld.paper` / `.ink`) resolve into a semantic `VirgoTheme`
(background/raised/primary/secondary/rule/accent). The resolution convention is deliberate:

- Engraved screens and **all** world-shared components (button styles, etc.) read
  `@Environment(\.theme)` so they adapt to whichever surface hosts them.

Fonts are bundled `.ttf` files registered at runtime by `AppFonts.registerAll()` (called from
`VirgoApp.init`), not via Info.plist — it falls back to scanning `Bundle.allBundles` so fonts also
resolve in the XCTest host.

#### Toybox Design System (temporary coexistence with Engraved)
`Virgo/design/Toybox/` and `Virgo/components/Toybox/` coexist temporarily with the Engraved world
while screens migrate one by one; HPA-1070 removes the Engraved tokens/fonts/components after
migration completes. The Engraved guidance above stays in force until then.

**Migrated screens:** Songs (`SongsTabView` with its header, song card, narrow row and empty states, and the server
list it hosts: `ServerSongsView` and `ServerSongRow`), Metronome, Scores (`ScoresView`), gameplay, session results
(`SessionResultsView`), and Settings. Results are no sheet: `GameplayView` shows them
in the same window, over the gameplay column, which stays mounted but hidden (`toyboxKeptMounted`) so Play again
starts at once. All their texts come from one value, `SessionResultsContent`, set when a run ends. Tapping a song
presents the Toybox song sheet (`SongSheet`, which draws copied `SongSheetContent` values because it deletes its own song); the difficulty picker
is gone, and the sheet is the only place a song is deleted — Scores has no Delete button and
`ServerSongService.deleteLocalSong` no longer posts a notice. A row's trophy control closes the sheet and shows
that chart in Scores. `ScoresView` stays mounted behind the other screens, so it draws copied `ScoresContent`
values too: it copies them again when it becomes active, when the song list changes and when the store saves while
it is active, and looks a model up by ID only to play or preview it. An attempt counts for Best only if the whole
run was at full speed (`ScoreRecord.atFullSpeed`, saved with each attempt); every other run is shown as practice.
The trophy goes to the kept attempt that set the chart's best (`ScoreRecord.setNewBest`), never to one that only has the same score.
UI-test seeds (`-UITesting`) record two Thunder Beat attempts (a full-speed Easy best and a 75% Medium run, through
`ScorePersistenceService.recordAttempt`) so the sheet's score chips and Scores render without playing.
`ContentView` owns the selected destination and the `ScoresSelection`, because gameplay replaces the floating-dock
shell (`ToyboxAppShell`): leaving gameplay returns to where it was started. The shell paints the Toybox ground around
the dock for every destination. `SettingsView` shows its three sections (`SettingsSection`) on `ToyboxListDetailFrame`,
and each section draws itself in a `SettingsPanel`, which is the card beside the list or the narrow screen with its own
back button. Drum notation is `DrumStaffEditor` over `DrumStaffGeometry`. Input (`InputSettingsView`) has one
`InputMappingRow` per drum under the `MIDISourceBar`, which is the only view that observes hits. It listens to MIDI
only while it is the open section of the active destination, and has no Key column on iPad, where nothing hears a
key. `MetronomeScreen` draws the metronome and `MetronomeControls`, one for the whole app like the engine, owns the
chosen tempo and time signature. Each tempo or signature set on a running `MetronomeEngine` restarts the bar with an
accented click, so `MetronomeControls` sends a tempo only after 100 ms of stillness, and both together through one
stop and start.

**Theme & appearance:** `ToyboxTheme.light` / `.dark` / `.resolve(_ colorScheme: ColorScheme)`;
components read `@Environment(\.colorScheme)` directly — there is no second theme
`EnvironmentKey` and no fixed-world override; the existing `AppearanceMode` setting drives the
effective scheme. `.toyboxSurface()` applies the resolved ground fill. Semantic roles: `ground`,
`card`, `ink`, `mutedText`, `outline`, `unavailableOutline` (dashed `#7F7890` Light / `#7D72A3`
Dark), `shadow`, `selectedFill`/`selectedText` (inverted ink), `neutralChip`, `textOnCandy`
(`#17131F` in both modes), `progress` (grape `#B79CFF`), `alert` (pink `#FF94CE`), six `ToyboxCandy`
tints (`tomato`, `mint`, `sun`, `sky`, `pink`, `grape`), `paleTint(_:)` (candy card fill at
`paleTintOpacity`, paired with `tintedCardOutline`; the `.pad` strength is for beat pads), `tick`, exhaustive `TimingAccuracy.toyboxColor`
(`perfect`=mint, `great`=sky, `good`=sun, `miss`=tomato), and `toyboxCandy` extensions on
`Difficulty` (`easy`=mint, `medium`=sky, `hard`=sun, `expert`=tomato), `DrumType` and
`AppDestination`. Gameplay follows the Appearance setting: `GameplayView` resolves
`GameplayNotationColors` once and passes them to the sheet as plain values that are part of
`GameplayStaticNotationInput` equality. Gameplay has no tempo chip; the speed control is a ticked
slider with no presets, the readout comes from `PracticeSettingsService.speedReadout`, and the
metronome click is a round icon button.

**Design rules (HPA-1012 roadmap; apply to every screen ticket):**
- Selected state is always ink fill with white text (inverted in Dark).
- Grape is progress, values, and celebration; pink is alerts and conflicts, always with a warning icon. (Status roles; the categorical mappings reuse the candy hues.)
- For judgment and status semantics, mint/sky/sun/tomato mean Perfect/Great/Good/Miss only, on gameplay and results (labels always accompany color); the categorical level, drum and destination mappings and the metronome's beat pads reuse the candy hues (one colour per level, drum and destination).
- 3pt outline = card or control; chips, status labels, and stat tiles are flat fills with no outline.
- Dashed outline = unavailable only. The one exception is a practice run's bar in the Scores strip.
- Hard offset shadows (6 cards, 4 small, 8 confirm, 2 knob), never blurred; pressed
  shadowed controls shift into their shadow footprint with zero parent reflow. Only decorative
  stickers tilt (1–3°).
- Minimum 44×44pt interactive targets; one ink pill per card is the main action; destructive
  actions are text buttons that ask first via `.toyboxConfirmation(...)`.
- One colour per level, drum and destination.
- Difficulty pads show only the charts a song actually has.
- Icon-only buttons get a VoiceOver label plus a macOS `.help` tooltip.
- `Difficulty.color` is legacy for Engraved screens and must not be extended.

**Typography & Rubik:** single bundled variable TTF `Virgo/Resources/Fonts/Rubik-Variable.ttf`
(+ `Rubik-OFL.txt`, official Google Fonts source) registered via the unchanged
`AppFonts.registerAll()`. `RubikFont` loads and caches that file directly (never a same-named
system font). Because SwiftUI `.custom(...).weight(...)` collapses `.heavy`/`.black`,
`RubikFont.font(weight:size:)` pins the CoreText `'wght'` axis (500/700/800/900) and bridges via
cross-platform `Font(ctFont)`. `ToyboxType` roles are `ToyboxFontSpec` values applied through the
`.font(...)` overload, which scales sizes with Dynamic Type before pinning the axis;
`.monospacedDigit()` is preserved for numeric values.

**Shared slab & component paths:**
- `Virgo/design/Toybox/`: `RubikFont`, `ToyboxTheme`, `ToyboxCandy`, `ToyboxType`, `ToyboxMetrics`,
  `ToyboxSlabModifier` (`.toyboxSlab(...)` — the single slab/shadow geometry owner),
  `ToyboxSongTint` (deterministic CryptoKit SHA-256 first-byte `% 6` over `ServerSong.songId` /
  `Song.serverSongId`; `nil` → `.sun`).
- `Virgo/components/Toybox/`: `ToyboxCard`, `ToyboxButtons` (ink pill, outline, round icon,
  destructive text), `ToyboxSheet` (the one shared filled `.sheet` presentation), `ToyboxSegmentedControl`,
  `ToyboxSlider`, `ToyboxToggle`, `ToyboxFeedback`
  (chip, status label, alert bar, empty-state card), `ToyboxConfirmation` (card, guard,
  `.toyboxConfirmation(...)` native sheet), `ToyboxDrumRing` + `ToyboxPreviewBadge`,
  `ToyboxDrumPicture` (one drawing per drum),
  `ToyboxDifficultyPads` (on the existing `Difficulty`), `ToyboxSticker` + `ToyboxJudgmentBadge`,
  `ToyboxStatTile`, `ToyboxProgressBar`, `ToyboxConfetti`, `ToyboxScreenHeader`,
  `ToyboxListDetailFrame` (800pt split breakpoint, `showsDetail` owned by the caller, explicit activation
  closure, no nested stack) + `ToyboxSelectableRow`.

**Previews & hosted verification:** `#if DEBUG` gallery sections and Light/Dark `#Preview`s live in
`Virgo/components/Toybox/Previews/` (never linked from `MainMenuView`, `VirgoApp`, or launch
arguments). Hosted tests use `rasterizeHostedView(..., colorScheme:, outputURL:)` (which syncs
SwiftUI `colorScheme` and `NSHostingView.appearance`) and `hostedAccessibilityLabels(of:viewport:)`.

## Key Technical Patterns

### SwiftData Concurrency
Accessing `song.charts` or `chart.notes` during UI rendering causes crashes. Use the async caching pattern:
```swift
@State private var cachedItems: [Item] = []
// In .task modifier: load asynchronously, update @State on main thread
```
`SwiftDataRelationshipLoader` provides standardized helpers for this.

Songs are deleted in a background context, and a retained model of a deleted row still says `isDeleted == false`;
reading it ends the app. So wrap the check (`isModelAvailable`, then `hasStoreRow`) and the reads in one
`await SongStoreLock.read { }`, or `tryRead { }` where the code can't wait: the delete saves under the same lock. That
save can take seconds for a song with many notes, so the main thread must never block on the lock.

### @Observable vs @ObservableObject
`GameplayViewModel` uses Swift 5.9's `@Observable` macro (not `ObservableObject`). This requires `import Observation` and avoids the `@Published` wrapper—all stored properties are automatically tracked.

### SwiftUI Performance: Avoid @Published in Complex View Hierarchies
Frequently-updating `@Published` properties on `@EnvironmentObject` or `@ObservedObject` force re-evaluation of every dependent view. `MetronomeEngine.$currentBeat` must NOT be observed directly in `GameplayView` (which contains hundreds of notation subviews). Instead, `GameplayViewModel` subscribes via Combine and batches visual updates.

### Test Environment Detection
`TestEnvironment.isRunningTests` (checks `XCTestCase` class existence) is used by audio components to skip AVFoundation initialization. `LaunchArguments` defines shared constants (`-UITesting`, `-ResetState`, `-SkipSeed`) for UI test launch configuration; with `-UITesting` the Settings screen keeps drum positions and input mappings in a store of its own (`LaunchArguments.settingsStore`). `ContentStartupPolicy` encodes the pure startup-action decision logic as a testable enum.

### Test Framework
All unit tests use **Swift Testing** (`import Testing`, `#expect`, `#require`, `@Suite`), not XCTest. `TestContainer` in `TestHelpers.swift` provides isolated in-memory `ModelContainer`/`ModelContext` instances per test to prevent SwiftData state leakage.

Test ownership follows behavior: new tests live with the behavior owner they cover. HPA-583 deleted
the campaign `Coverage`/`Patch` bucket suites — do not recreate them or route new coverage into
bucket-style suites.

### Audio/Metronome Synchronization
BGM (`AVAudioPlayer`) and metronome are synchronized using a common `CFAbsoluteTime` start point, converted to `AVAudioTime` for sample-accurate scheduling. Speed changes reschedule both engines with a shared `startTime` to prevent drift.

### Gameplay Regression Debugging Lessons
- Treat gameplay timing, BGM audio, notation layout, row scrolling, and input timing as one system when investigating sync drift or lag. `GameplayViewModel` is the hub to inspect first because it fans out to the playhead, current row, scoring, metronome configuration, BGM clock, and input timing.
- For DTX fixture audio on macOS, do not rely on OGG playback through `AVAudioPlayer`. Persist a playable path such as `bgm.m4a`; stable-ID re-import re-resolves BGM/preview paths from current fixture assets and clears paths for missing assets. Reset/reseed local development data after non-path representation changes.
- Gameplay layout must know the available row width before `setupGameplay()` builds the first visible notation layout. Seed the GeometryReader width before setup, and keep pre-setup row-width updates from building throwaway layouts; otherwise the user sees a first layout and then a later repack with different measure grouping.
- On macOS UI tests, `app.windows.count` can include auxiliary XCTest/accessibility windows. To check whether gameplay and the tab shell are mounted simultaneously, assert one window contains `gameplayRoot` and assert `appTabShell`/tab bars are absent instead of asserting the raw window count.
- Swift Testing method selectors can report "Executed 0 tests" when the generated test name does not match the guessed selector. Prefer suite/class selectors for focused verification unless the exact selector is already proven.
- Avoid running concurrent `xcodebuild` commands against the same `-derivedDataPath`; they can lock `XCBuildData/build.db`. Run Xcode build/test verification sequentially when sharing derived data.
- Regression coverage for bundled DTX fixtures only works if the required audio/chart assets are available in CI or committed/generated by a reliable setup step. An ignored local `bgm.m4a` is not enough to prevent future audio regressions on fresh checkouts.
- The repository commits the fixture assets tests actually need from `Virgo/Fixtures/soukyuu_e_no_shouka/` (`SET.def`, the `.dtx` charts, `bgm.m4a`, and `preview.mp3`); `.gitignore` excludes the `.ogg`/`.xa`/`.jpg` drum samples. Do not add tests that depend on them.
- Do not apply `.appThemeRoot()`, `.preferredColorScheme()`, or any other modifier to `VirgoApp.rootView`'s `WindowGroup` content. macOS derives its window-restoration identifier from the SwiftUI view-type signature; changing it makes restoration fail after rapid launch/terminate cycles (UI tests), leaving the app running with no window. `MainMenuView` applies those modifiers inside its own body and resolves its own theme for exactly this reason.

## Project Structure
```text
Virgo/
├── Virgo.xcodeproj/
├── Virgo/
│   ├── VirgoApp.swift           # App entry point; SwiftData Schema, MetronomeEngine, font registration
│   ├── components/              # Reusable UI components (song rows, the song sheet, Toybox parts)
│   ├── views/                   # Feature views (MainMenuView is the root screen, GameplayView, etc.)
│   │   └── subviews/            # View decompositions
│   ├── viewmodels/              # GameplayViewModel + its 5 extension files, MetronomeControls
│   ├── models/                  # SwiftData models + rhythm value types
│   ├── services/                # Business logic services (ScorePersistenceService, PracticeSettingsService, etc.)
│   ├── utilities/               # Audio engines, DTX/rhythm parsing, timeline, input, MIDI, server, logging
│   ├── design/                  # Theme, Palette, Typography, Spacing, font registration
│   ├── layout/                  # Rhythm analysis, snapshot, projection & preparation into the package
│   ├── constants/               # Drum type definitions
│   ├── GraphQL/                 # .graphql operations + committed Apollo-generated code
│   ├── Config/                  # ServerEndpoints.env (gitignored) + .example template
│   ├── Fixtures/                # Bundled DTX fixture (soukyuu_e_no_shouka)
│   ├── Resources/Fonts/         # Bundled .ttf files
│   └── Assets.xcassets/
├── VirgoTests/                  # Unit tests (Swift Testing framework, not XCTest)
├── VirgoUITests/                # UI automation tests
├── Packages/DrumNotation/       # Local package: notation engraving + static DrumNotationView
├── Packages/PianoScore/         # Local package: MuseScore piano import, playable score, sheet drawing
├── docs/                        # PRD, superpowers plans/specs
├── scripts/                     # setup-git-hooks.sh
└── server/                      # Legacy local REST fixture server (not the GraphQL backend)
```

## `server/` — Legacy REST Fixture Server

**This is not the backend the app talks to.** The catalog now goes through GraphQL
(`ServerConfig.graphQLEndpoint` → `ApolloSimfileClient`); `server/main.py` only exposes REST routes
(`/dtx/list`, `/dtx/download/...`, `/dtx/metadata/...`) over `server/dtx_files/` and is kept for local
DTX experimentation. Point `GRAPHQL_ENDPOINT` at a real GraphQL backend for catalog work.

```bash
# Initial setup (uses uv, not pip)
cd server && uv sync

# Start local server
cd server && uv run uvicorn main:app --host 127.0.0.1 --port 8001 --reload
```

- Parses `SET.def` files with multi-encoding fallback (UTF-16 → Shift-JIS → UTF-8)
- CORS-enabled; Cloudflare Workers deployment supported
