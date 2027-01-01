//
//  SongStoreLock.swift
//  Virgo
//
//  Keeps a song and its charts in the store while the main actor copies them.
//

import Foundation
import SwiftData

/// A song is deleted in a background context. If that save commits between the check that a
/// model still has its store row and the first value read from it, the read ends the app. So
/// the save and each such check-and-copy take the same lock.
enum SongStoreLock {
    private static let lock = NSRecursiveLock()

    static func save(_ context: ModelContext) throws {
        try lock.withLock { try context.save() }
    }

    /// `copy` checks and reads in one go: nothing it checked can be deleted before it returns.
    static func read<Value>(_ copy: () throws -> Value) rethrows -> Value {
        try lock.withLock(copy)
    }
}
