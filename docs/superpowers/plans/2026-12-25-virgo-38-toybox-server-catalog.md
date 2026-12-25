# VIRGO-38 — Toybox server catalog: implementation plan

2026-12-25 · [VIRGO-38](https://app.plane.so/cwchanap/browse/VIRGO-38/) (was HPA-1016) · [Design spec](../specs/2026-12-25-virgo-38-toybox-server-catalog-design.md) · Base main `e2f5509`

One PR for the whole ticket. The spec owns the design values and decisions. This file owns the order and the checks. Tests change in the same step as the code they cover, and after each step the app builds and `VirgoTests` passes.

## Steps

### 1. Sizes from the catalog

- [ ] Keep each file's size in the catalog DTO, and store the BGM and preview sizes on `ServerSong`. The GraphQL query and the generated code do not change.
- [ ] Add the available levels to the server song loader's result, and count the audio in its total size. Share the downloader's level mapping with it. The old level text and chips stay until step 4, because the current row reads them.

### 2. Download progress

- [ ] Extend `FileDownloading` so a download reports bytes received. Implement it in `DTXAPIClient` with a delegate-driven data task, and update the test fakes. The callback is synchronous, as the spec describes. Existing status-code and error behaviour stays.
- [ ] Add `SongDownloadProgress` with unit tests: known sizes, some and all sizes unknown, a file larger than expected, a failed file, and late and out-of-order updates. A chart that has ended while a BGM of unknown size is still open stays below 100, shown and spoken. It publishes once per change of percentage or finished parts, and not otherwise.
- [ ] Feed it from `ServerSongDownloader`.

### 3. Service state and notices

- [ ] Return the closed result from `ServerSongDownloader`, with the charts that were skipped and the audio that could not be fetched. Update the existing partial-failure test: only Easy is saved, and the result names the Hard chart. Audio skipped because no audio server is configured is not reported.
- [ ] Replace `downloadingSongs` with the per-song download state, including failures and Retry. Clear it on import, on "already exists" and on delete. The current card and row keep using `isDownloading` until step 4.
- [ ] Give the alert bar its narrow layout, and its button an optional icon and identifier.
- [ ] Replace `errorMessage`, `warningMessage` and `AlertMessage` with the notice queue. In the same step, remove the two alerts from `SongsTabView` and show notices above both lists. Copy the song's title before the first `await`. A refresh failure uses only the refresh state, which clears when a refresh starts.
- [ ] Add the one automatic refresh to the service, and turn off waiting for a connection in the catalog client.
- [ ] Delete `deleteDownloadedSong` from the service and the status manager, with its tests.

### 4. Row and list

- [ ] Rebuild `ServerSongRow` with its three arrangements and four states, keeping the `serverSongRow-` identifier prefix.
- [ ] Add `ServerCatalogDisplayState` with unit tests for every row of the spec's table.
- [ ] Rebuild `ServerSongsView` as one list that draws that state, with the inputs the spec lists, and start the automatic refresh when it opens. Keep the loading, error and empty identifiers, and keep the rows keyed by `persistentModelID`.
- [ ] Give the empty-state card's button its optional icon, and share the no-matches card between both lists.
- [ ] Delete `ServerSongCard`, the Server grid columns, the loader's level text and chips, `DifficultyChip`, and the tests that only covered them.

### 5. UI tests and guidance

- [ ] `-ResetState` also deletes the cached `ServerSong` rows, so every UI test starts with an empty catalog.
- [ ] UI tests that open Server launch with one shared unreachable endpoint (`-GraphQLEndpointURL http://127.0.0.1:1/graphql`). The refresh then always fails, quickly, and no test depends on a real server.
- [ ] Replace `testServerSongsTab`, `testServerSongsEmptyState` and `testServerSongsRefreshButton` with one offline smoke test: open Server, and the refresh bar shows with its text and Try again. It does not test the refresh itself, because the same bar is there before and after a second failure. The hosted tests in C cover that and the other catalog states.
- [ ] Drop the `serverSongCard-` prefix and the unused empty-state check from the UI test helpers.
- [ ] `CLAUDE.md`: the Server list is on Toybox, progress lives in its own observable object, and the catalog refreshes once by itself when empty.

## E2E acceptance criteria (run by an agent)

Live checks run on one platform, an iPad simulator in landscape, through XcodeBuildMCP. Hosted macOS tests cover tooltips. The agent compares each screenshot with the ticket's boards.

### A. Automated gates

1. `swiftlint lint` reports no new errors.
2. `VirgoTests` and `VirgoUITests` pass on macOS, run serially with parallel testing off.
3. The iPad simulator build succeeds (`build_sim`).
4. `grep -rnE "ServerSongCard|serverSongCard-|DifficultyChip|AlertMessage\(|downloadingSongs|deleteDownloadedSong|No Server Songs" Virgo VirgoTests VirgoUITests --include=*.swift` finds nothing.

### B. Download flow (macOS unit tests)

1. **Bytes arrive in steps:** `DTXAPIClient`, with a test protocol that sends a body in several chunks, reports growing byte counts, all of them before it returns the data. A 404 still throws the status error.
2. **Whole song:** with a fake downloader that reports in steps, a song with charts, BGM and preview goes from 0 to 100 without falling. Parts tick in the order Charts, BGM, Preview, and the row's state ends as downloaded. With the BGM held before its first byte, an observer of the progress object sees the Charts tick at an unchanged percentage.
3. **Incomplete import:** when the BGM and one of two charts fail, the import succeeds, the BGM part never ticks, the bar still ends at 100, and one notice names the song, the chart and the BGM. With no audio server configured there is no notice and only Charts is listed.
4. **Failure and Retry:** when all charts fail, the state is failed. A second try with a working fake ends as downloaded.
5. **No old failure:** a download that ends with "already exists" leaves the row downloaded. When that song is then deleted, the row is not downloaded, not failed.
6. **Two downloads at once** keep separate progress, and a catalog refresh in the middle keeps both. With a download held at its audio, a refresh removes that song from the catalog, then the audio fails: the song is saved locally, and one notice has its original title.
7. **Redraws:** progress updates, part ticks included, do not notify observers of `ServerSongService`.
8. **Automatic refresh:** it runs once with an empty cache and not again after a failure. With songs cached, or without a model context, it does not run and is no longer pending.

### C. Hosted renders (macOS unit tests, PNGs written to `TOYBOX_ARTIFACT_DIR`)

1. **1280 × 832, Light and Dark,** all four row states and all six tints: matches the update board. "Duration · size" lines up across states, and the failed row is not clipped.
2. **1040, 834, 700 and 390, Light and Dark,** all four row states: matches the states board, with nothing clipped or overlapping. A long title is cut with an ellipsis and does not move the action area.
3. **Each catalog state in the spec's table, Light and Dark,** matches the states board. At 390 the alert bar's button sits under its text, and nothing is clipped. The gameplay alert bars still look the same at full width.
4. **Search:** with songs cached and no match, the no-matches card shows, never "Nothing on the server yet", and no automatic refresh starts. Clear search brings the list back.
5. **Refresh recovers:** the Songs screen, fed from the test's store, with a `MockSimfileFetcher` that fails. After the automatic refresh there is one call and the bar shows. Clear the error, add one song and press "Refresh server songs": there are two calls, the song's row shows and the bar is gone. The same passes with Try again.
6. **Accessibility:** Download, the bar and Retry name the song, the bar's value is the percentage, and the download tooltip equals its label.

### D. Live (XcodeBuildMCP, Light, then the screenshots again in Dark)

The agent runs a small throwaway server on the Mac, not committed. It answers the `Simfiles` query, serves the repository's bundled `.dtx` and audio files, sends the audio in slow chunks (under the client's 60-second limit per file), can hold a catalog response until told to send it, and can be told to answer with errors. The app is pointed at it with the launch arguments `-GraphQLEndpointURL http://127.0.0.1:<port>/graphql -R2BaseURL http://127.0.0.1:<port>`. **Every launch** uses `-UITesting -ResetState -SkipSeed` together with those two arguments, because the app ignores `-ResetState` without `-UITesting`. After each launch the agent taps Start, then Browse server.

If iOS refuses plain HTTP there, the agent allows local networking in `Info.plist` for this run only and does not commit it.

1. Fresh install, with the first catalog response held. Open Server: skeleton rows. Release the response: the list shows, without touching refresh. The Server count matches the server's list.
2. Tap Download on one song. Over several `snapshot_ui` calls the percentage rises and never falls, and the parts tick in order. While it runs, scroll the list and start a second download: both advance.
3. When it ends, the row shows the tick badge and the Downloaded count is one higher. Switch to Downloaded: the song is there, with the same pads when every chart was imported.
4. Make the server fail one song's charts. Its row shows "Download failed" and Retry in the same place in the list, with no modal alert. Restore the server and tap Retry: it completes.
5. Make the server fail only the BGM of another song. The song downloads, and a notice names it. Dismiss removes the notice.
6. Make the catalog query fail and tap refresh: the bar shows, and the list with its downloaded ticks stays. Restore the query and tap Try again: the bar goes away.
7. Search for "polka": the no-matches card shows. Clear search brings the list back.
8. Make the server return no songs and refresh: "Nothing on the server yet" shows, and Downloaded still has its songs. Refresh with songs again: they return with the right ticks.
9. Stop the server, relaunch and open Server: within a few seconds only the bar with "Check your connection and try again." shows.
10. `screenshot` at steps 2, 4, 6 and 8 matches the boards.

## Handoff

The implementation PR lists what differs from the ticket or board on purpose: catalog sizes instead of response sizes, the two size fields on `ServerSong`, the one automatic refresh, a refresh that fails at once without a network, the notice for skipped charts and missing audio, and the 240pt action area.
