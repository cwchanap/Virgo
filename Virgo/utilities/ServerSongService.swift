import Foundation
import SwiftData

/// A problem told to the player in a bar above the lists, until dismissed.
struct ServerSongNotice: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let message: String
    /// The catalog song an import notice is about.
    var songId: String?
}

/// What a server song's row shows while its download is neither not started nor done.
enum ServerSongDownloadState {
    case downloading(SongDownloadProgress)
    case failed
}

@MainActor
class ServerSongService: ObservableObject {
    @Published var isRefreshing = false
    @Published private(set) var catalogRefreshFailed = false
    /// True until the server list has opened once and had its chance to refresh by itself.
    @Published private(set) var isAutomaticRefreshPending = true
    /// Keyed by `ServerSong.songId`, which a catalog refresh keeps.
    @Published var downloadStates: [String: ServerSongDownloadState] = [:]
    @Published private(set) var notices: [ServerSongNotice] = []
    @Published var deletingSongs: Set<PersistentIdentifier> = []

    private var modelContext: ModelContext?
    private let cache: ServerSongCache
    private let downloader: ServerSongDownloader
    private let statusManager: ServerSongStatusManager

    init(
        config: ServerConfig = ServerConfig(),
        cache: ServerSongCache? = nil,
        downloader: ServerSongDownloader? = nil,
        statusManager: ServerSongStatusManager? = nil,
        saveModelContext: @escaping (ModelContext) throws -> Void = { context in try context.save() }
    ) {
        self.downloader = downloader ?? ServerSongDownloader(config: config)
        let resolvedStatusManager = statusManager ?? ServerSongStatusManager(saveContext: saveModelContext)
        self.statusManager = resolvedStatusManager
        self.cache = cache ?? ServerSongCache(
            fetcher: ApolloSimfileClient(endpointURL: config.graphQLEndpoint),
            statusManager: resolvedStatusManager,
            saveContext: saveModelContext
        )
    }

    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
    }

    // MARK: - Public API

    func loadServerSongs() async {
        // Cancelled-for-teardown callers (e.g. ContentView's lifecycle
        // task after its hosting container was released) must not fetch:
        // the context's instances are destroyed by then and the fetch
        // traps fatally instead of throwing.
        guard !Task.isCancelled, modelContext != nil else { return }
        await refreshDownloadStatus()
    }

    func refreshCatalog() async {
        // Two taps can land before the first one disables the button.
        guard !isRefreshing, let modelContext else { return }

        isRefreshing = true
        catalogRefreshFailed = false
        defer { isRefreshing = false }

        do {
            try await cache.refreshCatalog(modelContext: modelContext)
        } catch {
            catalogRefreshFailed = true
            Logger.error("Failed to refresh catalog: \(error)")
        }
    }

    /// The one refresh the app starts by itself: when the server list first opens with
    /// nothing cached. It is spent either way, so it never fires later in the same launch.
    func refreshCatalogIfEmpty() async {
        guard isAutomaticRefreshPending else { return }
        isAutomaticRefreshPending = false
        guard let modelContext,
              (try? modelContext.fetchCount(FetchDescriptor<ServerSong>())) == 0 else { return }
        await refreshCatalog()
    }

    func downloadAndImportSong(_ serverSong: ServerSong) async -> Bool {
        // Copied before the first await: a catalog refresh can delete this cache row.
        let songId = serverSong.songId
        let title = serverSong.title
        guard !isDownloading(serverSong), !serverSong.isDownloaded else { return false }
        guard let container = modelContext?.container else {
            Logger.error("No model context available to download \(title)")
            downloadStates[songId] = .failed
            return false
        }
        // What the last import reported, and its advice to delete the song, no longer holds.
        notices.removeAll { $0.songId == songId }
        let progress = SongDownloadProgress()
        downloadStates[songId] = .downloading(progress)

        let result = await downloader.downloadAndImportSong(serverSong, container: container, progress: progress)
        switch result {
        case .failed(let reason):
            Logger.error("Failed to download \(title): \(reason)")
            downloadStates[songId] = .failed
            return false
        case .imported(let chartWarnings, let missingAudio):
            addNotice(songId: songId, title: title, chartWarnings: chartWarnings, missingAudio: missingAudio)
        case .alreadyExists:
            break
        }
        // Reconciled before the state is cleared, so the row goes straight to downloaded.
        await refreshDownloadStatus()
        downloadStates[songId] = nil
        return result != .alreadyExists
    }

    func deleteLocalSong(_ song: Song) async -> Bool {
        // Use persistentModelID for unique dedup — title/artist could collide
        let songKey = song.persistentModelID

        // Check if already deleting to prevent race condition
        let isAlreadyDeleting = deletingSongs.contains(songKey)
        if isAlreadyDeleting {
            return false
        }

        // Copied before the first await: the song is gone once it is deleted.
        let title = song.title
        let serverSongId = song.serverSongId
        deletingSongs.insert(songKey)

        var success = false
        if let container = modelContext?.container {
            // Perform deletion work on background thread
            success = await statusManager.deleteLocalSong(song, container: container)
        }

        deletingSongs.remove(songKey)
        guard success else {
            notices.append(ServerSongNotice(
                title: "Couldn’t delete \(title).", message: "Try deleting it again from Scores."
            ))
            return false
        }
        // An old failure must not outlive the song it was about. A new download already running keeps its state.
        if let serverSongId, case .failed? = downloadStates[serverSongId] { downloadStates[serverSongId] = nil }
        // A refresh may have projected flags from the local song before the
        // detached deletion committed. Reconcile the current cache row now
        // that deletion has completed instead of leaving that replacement
        // with stale downloaded state.
        await refreshDownloadStatus()
        return true
    }

    func dismissNotice() {
        guard !notices.isEmpty else { return }
        notices.removeFirst()
    }

    /// One notice for everything an import could not bring over.
    private func addNotice(
        songId: String, title: String, chartWarnings: [String], missingAudio: [SongDownloadProgress.Part]
    ) {
        var sentences = chartWarnings
        if !missingAudio.isEmpty {
            let names = missingAudio.map { $0 == .bgm ? "BGM" : "preview" }.joined(separator: " and ")
            let (verb, pronoun) = missingAudio.count == 1 ? ("is", "it") : ("are", "them")
            sentences.append(
                "The \(names) \(verb) missing. To get \(pronoun), delete the song in Scores and download it again. "
                    + "Deleting it also erases its scores."
            )
        }
        guard !sentences.isEmpty else { return }
        notices.append(ServerSongNotice(
            title: "\(title) was downloaded with problems.", message: sentences.joined(separator: " "),
            songId: songId
        ))
    }

    private func refreshDownloadStatus() async {
        guard let modelContext = modelContext else { return }
        await statusManager.refreshDownloadStatus(modelContext: modelContext)
    }

    // MARK: - Helper Methods

    func isDownloading(_ serverSong: ServerSong) -> Bool {
        if case .downloading = downloadStates[serverSong.songId] { return true }
        return false
    }

    func isDeleting(_ song: Song) -> Bool {
        return deletingSongs.contains(song.persistentModelID)
    }
}
