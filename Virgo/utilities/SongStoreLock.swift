//
//  SongStoreLock.swift
//  Virgo
//
//  Keeps a song and its charts in the store while the main actor copies them.
//

import Foundation

/// A song is deleted in a background context. If that save commits between the check that a
/// model still has its store row and the first value read from it, the read ends the app. So
/// the save and each such check-and-copy take the same lock.
///
/// Saving the delete of a song with many notes takes seconds, so the main thread never waits
/// for the lock: a read is skipped or tried again later.
enum SongStoreLock {
    private static let lock = NSRecursiveLock()

    /// Waits for a running read. Only for a background thread.
    static func delete(_ save: () throws -> Void) rethrows {
        try lock.withLock(save)
    }

    /// `copy` checks and reads in one go: nothing it checked can be deleted before it returns.
    /// `nil` while a delete is being saved.
    static func tryRead<Value>(_ copy: () -> Value) -> Value? {
        guard lock.try() else { return nil }
        defer { lock.unlock() }
        return copy()
    }

    /// The same, once no delete is being saved. `nil` only if the task is cancelled before.
    @MainActor
    static func read<Value>(_ copy: () -> Value) async -> Value? {
        while !Task.isCancelled {
            if let value = tryRead(copy) { return value }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return nil
    }
}
