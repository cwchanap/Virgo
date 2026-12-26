import Foundation

enum DTXAPIError: LocalizedError {
    case invalidURL
    case noData
    case decodingError
    case networkError(Error)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid server URL"
        case .noData:
            return "No data received from server"
        case .decodingError:
            return "Failed to decode server response"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        }
    }
}

/// HTTP client used as a `FileDownloading` implementation by `ServerSongDownloader`.
/// The legacy REST configuration layer (`DTXServerURL`, `setServerURL`,
/// `testConnection`, `performRequest`) was removed after the GraphQL migration;
/// catalog access now goes through `ApolloSimfileClient` → `ServerConfig`.
class DTXAPIClient {
    internal let session: URLSession
    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults = .standard, session: URLSession? = nil) {
        self.userDefaults = userDefaults

        if let session = session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 30.0
            config.timeoutIntervalForResource = 60.0
            config.httpMaximumConnectionsPerHost = 2
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            config.waitsForConnectivity = true
            config.allowsConstrainedNetworkAccess = true
            config.allowsExpensiveNetworkAccess = true

            self.session = URLSession(configuration: config)
        }
    }
}

// MARK: - File Downloading

extension DTXAPIClient: FileDownloading {
    /// A data task with its own delegate: the `async` session calls do not report each chunk.
    func downloadData(
        from url: URL, onBytesReceived: @escaping @Sendable (Int64) -> Void
    ) async throws -> Data {
        let task = session.dataTask(with: url)
        let collector = DownloadCollector(onBytesReceived: onBytesReceived)
        task.delegate = collector
        do {
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    collector.deliver(to: continuation)
                    task.resume()
                }
            } onCancel: {
                task.cancel()
            }
        } catch let error as DTXAPIError {
            throw error
        } catch {
            throw DTXAPIError.networkError(error)
        }
    }
}

/// Collects one data task's body and reports its size as the chunks arrive.
/// The session calls a task's delegate serially, so only the hand-off to the caller needs the lock:
/// an already cancelled caller's task can end before the caller is registered.
private final class DownloadCollector: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Data, Error>?
    private var result: Result<Data, Error>?
    private let onBytesReceived: @Sendable (Int64) -> Void
    private var body = Data()
    private var hasBadStatus = false

    init(onBytesReceived: @escaping @Sendable (Int64) -> Void) {
        self.onBytesReceived = onBytesReceived
    }

    /// Resumes the caller with the task's result, now or when the task ends.
    func deliver(to caller: CheckedContinuation<Data, Error>) {
        let ended = lock.withLock {
            if result == nil { continuation = caller }
            return result
        }
        if let ended { caller.resume(with: ended) }
    }

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        hasBadStatus = (response as? HTTPURLResponse)?.statusCode != 200
        completionHandler(hasBadStatus ? .cancel : .allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        body.append(data)
        onBytesReceived(Int64(body.count))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let ended: Result<Data, Error>
        if hasBadStatus {
            // The cancellation above stands for the status, not for a cancelled download.
            ended = .failure(DTXAPIError.networkError(URLError(.badServerResponse)))
        } else if let error {
            ended = .failure(error)
        } else {
            ended = .success(body)
        }
        let caller = lock.withLock {
            result = ended
            return continuation
        }
        caller?.resume(with: ended)
    }
}
