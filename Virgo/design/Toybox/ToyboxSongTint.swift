import CryptoKit
import Foundation

/// Deterministic candy tint for song identities. The tint must be stable
/// across app launches for the same ID, so it derives from SHA-256 — never
/// from Swift `hashValue` (randomized per process) or list position.
enum ToyboxSongTint {
    /// Explicit immutable order matching the foundations board.
    /// Never reorder for display — song tint stability depends on it.
    static let palette: [ToyboxCandy] = [
        .tomato, .mint, .sun, .sky, .pink, .grape
    ]

    /// Deterministic candy tint for a song's catalog/server ID.
    /// `nil` (ID-less UI-test fixtures) maps to fixed `.sun`.
    static func candy(for songId: String?) -> ToyboxCandy {
        guard let songId else { return .sun }
        // Array(...) so `.first` binds to Collection.first — on the Digest
        // protocol itself this SDK resolves bare `.first` to `first(where:)`.
        let digest = Array(SHA256.hash(data: Data(songId.utf8)))
        guard let firstByte = digest.first else { return .sun }
        return palette[Int(firstByte) % palette.count]
    }
}
