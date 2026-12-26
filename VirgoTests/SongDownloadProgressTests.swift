import Testing
import Combine
@testable import Virgo

@Suite("Song Download Progress Tests")
@MainActor
struct SongDownloadProgressTests {
    private func makeProgress(_ files: [(part: SongDownloadProgress.Part, size: Int)]) -> SongDownloadProgress {
        let progress = SongDownloadProgress()
        progress.plan(files)
        return progress
    }

    @Test("Lists the parts being fetched, in Charts, BGM, Preview order")
    func testParts() {
        let progress = makeProgress([(.preview, 1), (.charts, 1), (.charts, 1)])

        #expect(progress.state.parts == [.charts, .preview])
        #expect(progress.state.percentage == 0)
        #expect(progress.state.finishedParts.isEmpty)
    }

    @Test("Percentage is the bytes received over the expected bytes of every file")
    func testKnownSizes() {
        let progress = makeProgress([(.charts, 100), (.bgm, 900)])

        progress.receive(50, file: 0)
        #expect(progress.state.percentage == 5)

        progress.end(file: 0)
        progress.finish(.charts)
        #expect(progress.state.percentage == 10)
        #expect(progress.state.finishedParts == [.charts])

        progress.receive(450, file: 1)
        #expect(progress.state.percentage == 55)

        progress.end(file: 1)
        progress.finish(.bgm)
        #expect(progress.state.percentage == 100)
        #expect(progress.state.finishedParts == [.charts, .bgm])
    }

    @Test("A file of unknown size has no weight, and the bar stays below 100 while it is open")
    func testSomeSizesUnknown() {
        let progress = makeProgress([(.charts, 100), (.bgm, 0)])

        progress.receive(5_000, file: 1)
        #expect(progress.state.percentage == 0)

        progress.end(file: 0)
        #expect(progress.state.percentage == 99)

        progress.end(file: 1)
        #expect(progress.state.percentage == 100)
    }

    @Test("With every size unknown the bar stays at 0 until all files have ended")
    func testAllSizesUnknown() {
        let progress = makeProgress([(.charts, 0), (.bgm, 0)])

        progress.receive(5_000, file: 0)
        progress.end(file: 0)
        #expect(progress.state.percentage == 0)

        progress.end(file: 1)
        #expect(progress.state.percentage == 100)
    }

    @Test("A file larger than expected counts no more than its expected size")
    func testLargerThanExpected() {
        let progress = makeProgress([(.charts, 100), (.bgm, 100)])

        progress.receive(500, file: 0)

        #expect(progress.state.percentage == 50)
    }

    @Test("A file that ends without its bytes, as a failed one does, counts in full")
    func testFailedFile() {
        let progress = makeProgress([(.charts, 100), (.bgm, 100)])

        progress.end(file: 0)

        #expect(progress.state.percentage == 50)
        #expect(progress.state.finishedParts.isEmpty)
    }

    @Test("Late and out-of-order updates never move the bar back")
    func testLateAndOutOfOrderUpdates() {
        let progress = makeProgress([(.charts, 100), (.bgm, 100)])

        progress.receive(80, file: 0)
        progress.receive(30, file: 0)
        #expect(progress.state.percentage == 40)

        progress.end(file: 0)
        progress.receive(90, file: 0)
        #expect(progress.state.percentage == 50)
    }

    @Test("A fraction that rounds up to 100 shows 99 until the last file has ended")
    func testNeverRoundsUpToFinished() {
        let progress = makeProgress([(.bgm, 1_000)])

        progress.receive(996, file: 0)
        #expect(progress.state.percentage == 99)

        progress.end(file: 0)
        #expect(progress.state.percentage == 100)
    }

    @Test("Publishes once per change of percentage or finished parts, and not otherwise")
    func testPublishesOnlyChanges() {
        let progress = makeProgress([(.charts, 10_000)])
        var published: [SongDownloadProgress.State] = []
        let subscription = progress.$state.dropFirst().sink { published.append($0) }
        defer { subscription.cancel() }

        progress.receive(100, file: 0)   // 1%
        progress.receive(120, file: 0)   // still 1%
        progress.finish(.charts)         // a tick at an unchanged percentage
        progress.finish(.charts)         // nothing new
        progress.end(file: 0)            // 100%
        progress.end(file: 0)            // nothing new

        #expect(published.map(\.percentage) == [1, 1, 100])
        #expect(published.map(\.finishedParts) == [[], [.charts], [.charts]])
    }
}
