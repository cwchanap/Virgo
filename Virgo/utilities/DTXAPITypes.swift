import Foundation

/// Minimal file download seam used by the downloader (mockable in tests).
protocol FileDownloading {
    /// `onBytesReceived` gets the running byte count, from any thread, before the data is returned.
    func downloadData(
        from url: URL, onBytesReceived: @escaping @Sendable (Int64) -> Void
    ) async throws -> Data
}
