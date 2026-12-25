# VIRGO-38 — Toybox Songs: server catalog rows and download states

2026-12-25 · Proposed · [VIRGO-38](https://app.plane.so/cwchanap/browse/VIRGO-38/) (was HPA-1016) · Roadmap VIRGO-34 · [Implementation plan](../plans/2026-12-25-virgo-38-toybox-server-catalog.md)

Baseline: main `e2f5509`. The only blocker, VIRGO-37 (Songs screen), is done.

Design source, all attached to the ticket:

- **Update board (2026-12-19):** the full-width list, Light and Dark. It wins where boards differ.
- **States board (2026-12-25, `virgo-38-server-catalog-states`):** drawn for this plan. It shows what the update board leaves out, with the newer colours: the failed row, loading, empty, no matches, the alert bars, 834pt and 390pt.
- **Earlier board (2026-12-12):** the origin of the state wording.

## Goal and scope

Move the Server list to Toybox, and show real download progress and failures in the row instead of a spinner and a modal alert.

In scope:

1. One tinted row per server song, at every width, with four states: not downloaded, downloading, downloaded, failed.
2. Download progress: one percentage per song, and a tick for each finished part.
3. Catalog states: loading, refresh failed, empty, and search with no matches.
4. Inline alert bars in place of both modal alerts on the Songs screen.

Non-goals:

- Queueing, cancelling, resuming or background downloads. Server-side search or paging.
- Retrying only the missing audio of a song that is already downloaded.
- The song sheet and song deletion (VIRGO-39).
- Moving chart parsing off the main thread. It stays where it is today.
- Download time limits. With no connection, a download still waits up to a minute before it fails, as today.
- A message on the Scores tab when deleting a song fails there (VIRGO-39).
- Migration of cached catalog rows, security hardening and rare edge cases.

## Two findings that change the ticket's decisions

**1. The catalog already has the audio sizes.** The ticket says it lists chart sizes only, so the audio size must come from each response as its file starts. But the app's query already asks for `files { key size }`, and the client throws `size` away.

Learning sizes late would also break the bar. Charts are small and come first, so it would reach 100% before the BGM starts, then sit there. So the client keeps the sizes from the catalog, and the total is known before the first byte. The row can then show the whole song's size, as the board does ("6.2 MB"), not only its charts.

This adds two stored sizes to `ServerSong` (BGM and preview, 0 when unknown). It is a small exception to the roadmap's "no data model changes". Cached rows show the chart size until the next refresh.

**2. The catalog is never loaded by itself.** Only the refresh button fetches it. A new user who taps "Browse server" would read "Nothing on the server yet" before the app has asked. So the app refreshes once by itself when the Server list opens with an empty cache, at most once per launch.

The catalog client also stops waiting for a connection (`waitsForConnectivity` off). Today a refresh without a network can hang for up to a minute, which would leave a new user on the loading rows. Now it fails at once and shows Try again. The rest of the refresh does not change.

## Architecture

| Unit | Responsibility |
|---|---|
| `FileDownloading` / `DTXAPIClient` | The existing seam. A download also reports the bytes received so far, through a synchronous `@Sendable (Int64) -> Void` callback. |
| `SongDownloadProgress` (new) | One observable object per running download. Pure arithmetic: fraction and finished parts. No I/O. |
| `ServerSongDownloader` | Lists the files it will fetch with their expected sizes, then feeds the progress object on the main actor. Returns a closed result instead of `(Bool, String?)`. Order and import rules do not change. |
| `ServerSongService` | Owns one state per song (`downloading` or `failed`), the refresh state, the one automatic refresh, and a queue of notices. Writes the notice texts. |
| `ServerSongRow` (rebuilt) | Draws a song and its state. Values and closures in, no service. |
| `ServerCatalogDisplayState` (new) | Closed enum and the pure function that picks it: loading, unavailable, empty, no matches, songs. |
| `ServerSongsView` | Draws that state. Gets the filtered songs, whether anything is cached, the search text with its clear action, and the `SongsHeaderLayout` from `SongsTabView`. Measures nothing itself. |
| `SongsTabView` | Shows the oldest notice above either list, in place of the two alerts. Both lists share its no-matches card. |

Deleted: `ServerSongCard`, the Server grid columns, the loader's level text and difficulty chips, and `deleteDownloadedSong` in the service and the status manager, which only tests call.

### Download state

The service keeps one published dictionary from song ID to `downloading(progress)` or `failed`. It replaces `downloadingSongs`. A row resolves its state in this order: downloaded, downloading, failed, not downloaded.

- **Failures last for the session.** Retry starts the same download again and clears the failure. The reason goes to the log. The row says only "Download failed", as in the ticket.
- **States are keyed by song ID,** so a catalog refresh during a download does not lose them.
- **The downloader returns a closed result:** `imported(chartWarnings:missingAudio:)`, `alreadyExists` or `failed(reason)`. Only `failed` stores a failure. The other two clear the song's entry and reconcile the download status, so a song already in the library becomes downloaded.
- **Names for notices are copied before the first `await`,** for downloads and for deletes. A catalog refresh deletes and replaces every `ServerSong`, so the service never reads the model after an import returns.
- **Deleting a song clears its entry too,** so its row goes back to not downloaded, never to an old failure.

### Progress

- **Fraction** = bytes received over expected bytes, across the files that will really be fetched. Audio counts only when the song has it and an audio server is configured.
- **Each file is capped at its expected size,** and counts in full once it ends, whether it succeeded or not. A file of unknown size has no weight, so it never moves the bar. When every size is unknown, the fraction is 0 until all files have ended, then 1.
- **100% means finished.** While any planned file has not ended, the fraction is capped at 0.99, for the bar and the spoken value alike. Otherwise a BGM of unknown size, or one that rounds up from 99.5%, would show 100% while it still loads.
- **It never goes backwards.** Updates can arrive late or out of order, so the object ignores lower values.
- **Redraws:** it publishes when the whole percent or the set of finished parts changes, and both change together. The percentage changes at most 100 times per song. A part can tick at an unchanged percentage, as a small chart next to a large BGM does. Clamping and rounding come from `ToyboxProgressMath`, so the bar and its spoken value always agree. The row's progress area is its only reader. `ContentView` observes the service, so a percentage published there would redraw the whole app shell.
- **Parts** are Charts, BGM and Preview, showing only those being fetched. A part ticks when it has been saved. Charts tick when all chart files are done and at least one was imported.

The bytes come from a data task with its own delegate. The `async` `URLSession` calls do not deliver the per-chunk callback. The delegate calls the callback directly for each chunk, so every count is reported before the data is returned. A response other than 200 is cancelled before its body and still reports the status error, not a cancellation. Cancelling the caller cancels the task.

### Notices

One queue replaces `errorMessage` and `warningMessage`. Songs shows the oldest as a pink bar with Dismiss. Starting another download no longer wipes an unread warning.

| Event | Shown |
|---|---|
| Refresh failed | Bar over the Server list with Try again, cleared when a refresh starts |
| Download failed | In the row |
| Imported with chart warnings | Notice that names the song |
| Some charts could not be imported | Same notice, naming those charts (new) |
| BGM or preview could not be fetched | Same notice (new) |
| Delete failed | Notice that names the song |

Songs are deleted only from the Scores tab, so the delete notice waits on Songs until the user goes there. Showing it in Scores stays with VIRGO-39, which moves deletion to the song sheet.

One import gives at most one notice. The two new cases are there because a downloaded row looks complete: the design hides the parts line, and the pads show the catalog's levels. Today a skipped chart only reaches the log. The import rules stay: a song with at least one good chart is imported, and one whose charts all fail is not.

## Layout

The row follows the header's three arrangements (`SongsHeaderLayout`), so Songs keeps one set of breakpoints.

| Width | Row |
|---|---|
| 1040pt or wider | One line, 80pt high: ring, title and artist (230pt), pads, "duration · size", action area |
| 700 to 1040pt | Pads and "duration · size" under the title, action area on the right |
| Below 700pt | The same, but the progress bar or failure sits on its own line under the text |

- **Row:** the song's pale tint, 22pt radius, 4pt shadow, 14pt gap. Compact ring without preview, BPM text as on the Downloaded cards.
- **Action area:** right-aligned, 240pt in the one-line row. The board's 214pt is too narrow for "Download failed" and Retry side by side.
- **Not downloaded / downloaded:** 52pt round ink button / 52pt mint tick badge.
- **Downloading:** compact grape bar, percentage, and parts line.
- **Pads:** one per level the song has. The downloader's own mapping decides the level, so pads look the same before and after the download. The duration also uses the downloader's own format, and is left out when the catalog has none.
- **VoiceOver:** the button, bar and Retry each name the song.

### Catalog states

"Cached" means the whole catalog, before the search filter. A failed refresh can come with any cached list, so `no matches` and `songs` each carry that flag.

| Situation | Shown |
|---|---|
| Nothing cached, first refresh pending or running | "Loading the catalog…" and four skeleton rows, not animated |
| Nothing cached, refresh failed | Bar: "Check your connection and try again." |
| Nothing cached, refresh succeeded | "Nothing on the server yet" with Refresh |
| Songs cached, none match the search | "No songs match “…”" with Clear search |
| Songs cached, refresh failed | Bar: "Showing the songs from your last visit.", with the list or the no-matches card below |
| Songs cached, refreshing | The list stays, the refresh button is disabled |

**The automatic refresh always settles.** The first time the Server list opens, the service marks it as done, then refreshes only if nothing is cached and it has a model context. So it is never pending forever, and never fires later in the same launch.

The bars stay above the scrolling list, so a refresh that fails while the user is scrolled down is still seen. The alert bar and empty-state card each get an optional icon on their button, and the bar's button gets an optional accessibility identifier. At narrow widths the bar puts its button under the text, with the same `ViewThatFits` rule as the empty-state card. The gameplay bars share this component and get the same behaviour.

## Key trade-offs

- **Catalog sizes instead of response sizes.** A wrong size in the catalog makes the bar jump at the end of a file, but it stays within 0 to 100 and never goes backwards.
- **One row component instead of card and row.** The board draws a list at full width, so the grid has no use here.
- **Failures are not stored.** After a restart the row offers Download again, which does the same thing as Retry.
- **`bgmDownloaded` and `previewDownloaded` stay on the model** with no screen reading them. Removing them belongs to the closeout ticket (VIRGO-46).
