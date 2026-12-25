import Foundation

/// Progress of one running download. Only the row's progress area observes it, so a
/// changing percentage never redraws the rest of the app.
@MainActor
final class SongDownloadProgress: ObservableObject {
    enum Part: String, CaseIterable, Sendable {
        case charts = "Charts"
        case bgm = "BGM"
        case preview = "Preview"
    }

    struct State: Equatable {
        /// The parts being fetched, in `Part` order.
        var parts: [Part] = []
        var finishedParts: Set<Part> = []
        var percentage = 0
    }

    private struct File {
        let expected: Int64
        var received: Int64 = 0
        var isEnded = false
    }

    /// Changes only when the whole percent or the parts do.
    @Published private(set) var state = State()
    private var files: [File] = []

    /// Lists the files about to be fetched, in the order their indices are reported.
    /// A size of 0 means unknown.
    func plan(_ planned: [(part: Part, size: Int)]) {
        files = planned.map { File(expected: Int64(max($0.size, 0))) }
        update { state in
            state.parts = Part.allCases.filter { part in planned.contains { $0.part == part } }
        }
    }

    func receive(_ bytes: Int64, file index: Int) {
        // A report can arrive after the file ended, or after a later one.
        guard !files[index].isEnded, bytes > files[index].received else { return }
        files[index].received = min(bytes, files[index].expected)
        update { _ in }
    }

    /// The file is done, whether it was saved or not.
    func end(file index: Int) {
        files[index].isEnded = true
        update { _ in }
    }

    /// `part` has been saved.
    func finish(_ part: Part) {
        update { $0.finishedParts.insert(part) }
    }

    private var fraction: Double {
        if files.allSatisfy(\.isEnded) { return 1 }
        let expected = files.reduce(0) { $0 + $1.expected }
        guard expected > 0 else { return 0 }
        let done = files.reduce(0) { $0 + ($1.isEnded ? $1.expected : $1.received) }
        // 100% means finished.
        return min(Double(done) / Double(expected), 0.99)
    }

    private func update(_ change: (inout State) -> Void) {
        var next = state
        change(&next)
        next.percentage = max(next.percentage, ToyboxProgressMath.percentage(fraction))
        if next != state { state = next }
    }
}
