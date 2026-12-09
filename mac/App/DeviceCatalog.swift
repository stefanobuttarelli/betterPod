import Foundation

/// Synchronizes a paired player's records and keeps a discardable snapshot of the last library.
actor DeviceCatalog {
    private static let maximumTracks = 200_000
    private static let maximumCacheBytes = 64 * 1024 * 1024
    private let cacheFile: URL?

    private struct Snapshot: Codable {
        let libraryID: String
        let records: [LibraryRecord]
    }

    private struct Paging {
        let total: Int
        let revision: String
        let capabilities: Set<String>

        init(_ page: LanPage) throws {
            guard let total = page.total, (0...DeviceCatalog.maximumTracks).contains(total),
                  let revision = page.revision, !revision.isEmpty else {
                throw LibraryError("betterPod returned an unreadable library page.")
            }
            self.total = total
            self.revision = revision
            self.capabilities = Set(page.capabilities ?? [])
        }

        func nextOffset(_ page: LanPage, from offset: Int, count: Int) throws -> Int {
            guard page.revision == revision, page.total == total, Set(page.capabilities ?? []) == capabilities else {
                throw DeviceCatalog.libraryChanged()
            }
            let next = page.nextOffset ?? (offset + count)
            guard count <= LanEngine.libraryPageSize, next >= offset, next <= total,
                  next - offset == count, next > offset || next == total else {
                throw LibraryError("betterPod returned an invalid library page.")
            }
            return next
        }
    }

    init(cacheFile: URL? = nil) {
        self.cacheFile = cacheFile
    }

    func synchronize(
        _ session: LanSession,
        progress: @Sendable (Int, Int) async -> Void
    ) async throws -> (session: LanSession, records: [LibraryRecord]) {
        try Task.checkCancellation()
        let cacheFile = cacheFile ?? Self.defaultCacheFile()
        let cachedFileExists = cacheFile.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        let first = try LanEngine.page(session, offset: 0, catalog: true, includeRecords: !cachedFileExists)
        let paging = try Paging(first)
        var pairedSession = session
        pairedSession.supportsAlbumJoining = paging.capabilities.contains("album-join-v1")
        pairedSession.supportsAudioStreaming = paging.capabilities.contains("audio-stream-v1")
        if first.libraryId == nil, first.entries == nil {
            // Older versions ignore the catalog option and return ordinary records.
            pairedSession.catalogLibraryID = nil
            let records = try await readLegacy(session, first: first, paging: paging, progress: progress)
            return (pairedSession, records)
        }

        guard let libraryID = first.libraryId, Self.validLibraryID(libraryID), first.entries != nil else {
            throw LibraryError("betterPod returned an unreadable library index.")
        }
        pairedSession.catalogLibraryID = libraryID
        let cached = loadSnapshot(from: cacheFile, for: libraryID)
        let records = try await readCatalog(session, first: first, paging: paging, libraryID: libraryID,
                                            previous: cached?.records ?? [], progress: progress)
        try Task.checkCancellation()
        if cached?.records.count != records.count || zip(cached?.records ?? [], records).contains(where: {
            $0.path != $1.path || $0.catalogVersion != $1.catalogVersion
        }) {
            saveSnapshot(Snapshot(libraryID: libraryID, records: records), to: cacheFile)
        }
        return (pairedSession, records)
    }

    private func readLegacy(
        _ session: LanSession, first: LanPage, paging: Paging, progress: @Sendable (Int, Int) async -> Void
    ) async throws -> [LibraryRecord] {
        var records: [LibraryRecord] = []
        records.reserveCapacity(paging.total)
        var seen = Set<String>()
        var offset = 0
        var page = first
        while true {
            try Task.checkCancellation()
            guard let rows = page.tracks else { throw LibraryError("betterPod returned an unreadable library page.") }
            let next = try paging.nextOffset(page, from: offset, count: rows.count)
            for var row in rows {
                guard seen.insert(row.path).inserted else { throw Self.duplicateTrack() }
                row.catalogVersion = nil
                records.append(row)
            }
            await progress(next, paging.total)
            try Task.checkCancellation()
            if next == paging.total { return records }
            offset = next
            page = try LanEngine.page(session, offset: offset)
        }
    }

    private func readCatalog(
        _ session: LanSession, first: LanPage, paging: Paging, libraryID: String, previous: [LibraryRecord],
        progress: @Sendable (Int, Int) async -> Void
    ) async throws -> [LibraryRecord] {
        let cached = Dictionary(uniqueKeysWithValues: previous.map { ($0.path, $0) })
        var records: [LibraryRecord] = []
        records.reserveCapacity(paging.total)
        var seen = Set<String>()
        var offset = 0
        var page = first
        while true {
            try Task.checkCancellation()
            guard page.libraryId == libraryID, let entries = page.entries else { throw Self.libraryChanged() }
            let next = try paging.nextOffset(page, from: offset, count: entries.count)
            for entry in entries {
                guard !entry.path.isEmpty, Self.validVersion(entry.version) else {
                    throw LibraryError("betterPod returned an unreadable library index.")
                }
                guard seen.insert(entry.path).inserted else { throw Self.duplicateTrack() }
            }

            let fresh: [String: LibraryRecord]
            if let rows = page.tracks {
                fresh = try Self.versionedRecords(rows, entries: entries)
            } else {
                let missing = entries.filter { cached[$0.path]?.catalogVersion != $0.version }
                if missing.isEmpty {
                    fresh = [:]
                } else {
                    try Task.checkCancellation()
                    let reply = try LanEngine.readCatalog(session, paths: missing.map(\.path))
                    guard reply.libraryId == libraryID, reply.revision == paging.revision,
                          let returned = reply.entries, returned.count == missing.count,
                          (reply.skipped ?? []).isEmpty, let rows = reply.tracks else { throw Self.libraryChanged() }
                    var remaining = Dictionary(uniqueKeysWithValues: missing.map { ($0.path, $0.version) })
                    for entry in returned {
                        guard remaining.removeValue(forKey: entry.path) == entry.version else { throw Self.libraryChanged() }
                    }
                    fresh = try Self.versionedRecords(rows, entries: missing)
                }
            }

            for entry in entries {
                guard let row = fresh[entry.path] ?? cached[entry.path], row.catalogVersion == entry.version else {
                    throw Self.libraryChanged()
                }
                records.append(row)
            }
            await progress(next, paging.total)
            try Task.checkCancellation()
            if next == paging.total { return records }
            offset = next
            page = try LanEngine.page(session, offset: offset, catalog: true, includeRecords: cached.isEmpty)
        }
    }

    private static func versionedRecords(_ rows: [LibraryRecord], entries: [LanCatalogEntry]) throws -> [String: LibraryRecord] {
        guard rows.count == entries.count else { throw libraryChanged() }
        let versions = Dictionary(uniqueKeysWithValues: entries.map { ($0.path, $0.version) })
        var records: [String: LibraryRecord] = [:]
        for var row in rows {
            guard let version = versions[row.path], records[row.path] == nil else { throw libraryChanged() }
            row.catalogVersion = version
            row.cover = nil
            records[row.path] = row
        }
        return records
    }

    private static func validLibraryID(_ id: String) -> Bool {
        id.utf8.count == 32 && id.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    private static func validVersion(_ version: String) -> Bool {
        !version.isEmpty && version.utf8.count <= 128
    }

    private static func defaultCacheFile() -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "xyz.betterpod.share", isDirectory: true)
            .appendingPathComponent("WiFiLibrary", isDirectory: true)
            .appendingPathComponent("Catalog-v1.json", isDirectory: false)
    }

    private func loadSnapshot(from cacheFile: URL?, for libraryID: String) -> Snapshot? {
        guard let cacheFile, let fileSize = try? cacheFile.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              (1...Self.maximumCacheBytes).contains(fileSize),
              let data = try? Data(contentsOf: cacheFile, options: .mappedIfSafe), data.count <= Self.maximumCacheBytes,
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data),
              snapshot.libraryID == libraryID, snapshot.records.count <= Self.maximumTracks else { return nil }
        var seen = Set<String>()
        guard snapshot.records.allSatisfy({ row in
            !row.path.isEmpty && seen.insert(row.path).inserted && row.cover == nil &&
                row.catalogVersion.map(Self.validVersion) == true
        }) else { return nil }
        return snapshot
    }

    private func saveSnapshot(_ snapshot: Snapshot, to cacheFile: URL?) {
        guard let cacheFile, let data = try? JSONEncoder().encode(snapshot), data.count <= Self.maximumCacheBytes,
              !Task.isCancelled else { return }
        do {
            try FileManager.default.createDirectory(at: cacheFile.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: cacheFile, options: .atomic)
        } catch { /* The catalog is usable when its disk cache is unavailable. */ }
    }

    private static func libraryChanged() -> LibraryError {
        LibraryError("The betterPod library changed while loading. Connect or refresh again.")
    }

    private static func duplicateTrack() -> LibraryError {
        LibraryError("betterPod returned the same track twice. Refresh its library and try again.")
    }
}
