import Testing
import Foundation
import os
@testable import Virgo

@Suite("DTX API Client Networking Tests", .serialized)
struct DTXAPIClientNetworkingTests {
    private final class MockURLProtocol: URLProtocol {
        static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

        override class func canInit(with request: URLRequest) -> Bool {
            true
        }

        override class func canonicalRequest(for request: URLRequest) -> URLRequest {
            request
        }

        override func startLoading() {
            guard let handler = Self.requestHandler else {
                client?.urlProtocol(self, didFailWithError: URLError(.badURL))
                return
            }

            do {
                let (response, data) = try handler(request)
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            } catch {
                client?.urlProtocol(self, didFailWithError: error)
            }
        }

        override func stopLoading() {}
    }

    /// Answers with the status in the URL's last component ("200", "404"), then three
    /// chunks spaced out so the session delivers them one by one. "hang" never finishes.
    private final class ChunkedURLProtocol: URLProtocol {
        static let chunk = Data(repeating: 7, count: 4_000)

        override class func canInit(with request: URLRequest) -> Bool { true }

        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            let name = request.url!.lastPathComponent
            let response = HTTPURLResponse(
                url: request.url!, statusCode: Int(name) ?? 200, httpVersion: nil, headerFields: nil
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            guard name != "hang" else { return }
            for _ in 0..<3 {
                client?.urlProtocol(self, didLoad: Self.chunk)
                Thread.sleep(forTimeInterval: 0.1)
            }
            client?.urlProtocolDidFinishLoading(self)
        }

        override func stopLoading() {}
    }

    private final class ByteCounts: @unchecked Sendable {
        private let lock = NSLock()
        private var counts: [Int64] = []

        func append(_ count: Int64) { lock.withLock { counts.append(count) } }
        var values: [Int64] { lock.withLock { counts } }
    }

    /// Forwards to a real task, but returns from `cancel()` late, so the session reports the task's
    /// end before the client has registered its caller.
    private final class SlowCancelTask: URLSessionDataTask, @unchecked Sendable {
        private let task: URLSessionDataTask

        init(_ task: URLSessionDataTask) { self.task = task }

        override var delegate: URLSessionTaskDelegate? {
            get { task.delegate }
            set { task.delegate = newValue }
        }

        override func resume() { task.resume() }

        override func cancel() {
            task.cancel()
            Thread.sleep(forTimeInterval: 0.1)
        }
    }

    private final class SlowCancelSession: URLSession, @unchecked Sendable {
        private let session = URLSession(configuration: DTXAPIClientNetworkingTests.chunkedConfiguration())

        override func dataTask(with url: URL) -> URLSessionDataTask {
            SlowCancelTask(session.dataTask(with: url))
        }
    }

    private static func chunkedConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ChunkedURLProtocol.self]
        return configuration
    }

    private func makeChunkedClient() -> DTXAPIClient {
        DTXAPIClient(session: URLSession(configuration: Self.chunkedConfiguration()))
    }

    @Test("downloadData reports a growing byte count, all of it before the data is returned")
    func testDownloadDataReportsBytes() async throws {
        let counts = ByteCounts()

        let data = try await makeChunkedClient().downloadData(
            from: URL(string: "https://r2.example/200")!
        ) { counts.append($0) }

        #expect(data.count == 12_000)
        let reported = counts.values
        #expect(reported.count > 1, "Expected one report per chunk, got \(reported)")
        #expect(reported == reported.sorted())
        #expect(reported.last == 12_000)
    }

    @Test("A response other than 200 throws the status error and reports no bytes")
    func testBadStatusReportsNoBytes() async throws {
        let counts = ByteCounts()

        do {
            _ = try await makeChunkedClient().downloadData(
                from: URL(string: "https://r2.example/404")!
            ) { counts.append($0) }
            Issue.record("Expected downloadData to throw on a 404 response")
        } catch let DTXAPIError.networkError(error) {
            #expect((error as? URLError)?.code == .badServerResponse)
        }
        #expect(counts.values.isEmpty)
    }

    @Test("Cancelling the caller cancels the download")
    func testCancellation() async throws {
        let client = makeChunkedClient()
        let download = Task {
            try await client.downloadData(from: URL(string: "https://r2.example/hang")!) { _ in }
        }
        try await Task.sleep(nanoseconds: 100_000_000)

        download.cancel()

        do {
            _ = try await download.value
            Issue.record("Expected the cancelled download to throw")
        } catch let DTXAPIError.networkError(error) {
            #expect((error as? URLError)?.code == .cancelled)
        }
    }

    @Test("A caller that is already cancelled gets the cancellation")
    func testAlreadyCancelledCaller() async {
        let client = DTXAPIClient(session: SlowCancelSession())
        let thrown = OSAllocatedUnfairLock<Error?>(initialState: nil)
        // Not awaited: a lost completion would leave it suspended for ever.
        Task {
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try await client.downloadData(from: URL(string: "https://r2.example/hang")!) { _ in }
            } catch {
                thrown.withLock { $0 = error }
            }
        }

        let returned = await TestHelpers.waitFor(condition: { thrown.withLock { $0 != nil } }, timeout: 5)

        #expect(returned, "The cancelled download never returned")
        guard case .networkError(let cause)? = thrown.withLock({ $0 }) as? DTXAPIError else {
            Issue.record("Expected a network error, got \(String(describing: thrown.withLock { $0 }))")
            return
        }
        #expect((cause as? URLError)?.code == .cancelled)
    }

    private func makeClient(suiteName: String) -> (DTXAPIClient, UserDefaults, String) {
        let (userDefaults, fullSuiteName) = TestUserDefaults.makeIsolated(suiteName: suiteName)

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)

        let client = DTXAPIClient(userDefaults: userDefaults, session: session)
        return (client, userDefaults, fullSuiteName)
    }

    @Test("downloadData fetches bytes from an absolute URL")
    func testDownloadDataSuccess() async throws {
        let (client, userDefaults, suiteName) = makeClient(
            suiteName: "DTXAPIClientNetworkingTests.downloadData.\(UUID().uuidString)"
        )
        defer {
            MockURLProtocol.requestHandler = nil
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        let target = URL(string: "https://r2.example/song-a/ext.dtx")!
        MockURLProtocol.requestHandler = { request in
            #expect(request.url == target)
            let response = HTTPURLResponse(
                url: request.url ?? target, statusCode: 200, httpVersion: nil, headerFields: nil
            )!
            return (response, Data("chart-bytes".utf8))
        }

        let data = try await client.downloadData(from: target) { _ in }
        #expect(String(data: data, encoding: .utf8) == "chart-bytes")
    }

    @Test("downloadData throws network error for non-200 response")
    func testDownloadDataHandlesBadStatusCode() async throws {
        let (client, userDefaults, suiteName) = makeClient(
            suiteName: "DTXAPIClientNetworkingTests.badStatus.\(UUID().uuidString)"
        )
        defer {
            MockURLProtocol.requestHandler = nil
            userDefaults.removePersistentDomain(forName: suiteName)
        }

        MockURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(
                url: request.url ?? URL(string: "https://example.test")!,
                statusCode: 500,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data())
        }

        do {
            _ = try await client.downloadData(from: URL(string: "https://r2.example/song-a/bgm.ogg")!) { _ in }
            Issue.record("Expected downloadData to throw on 500 response")
        } catch let DTXAPIError.networkError(error) {
            guard let urlError = error as? URLError else {
                Issue.record("Expected DTXAPIError.networkError wrapping URLError.badServerResponse")
                return
            }
            #expect(urlError.code == .badServerResponse)
        }
    }
}
