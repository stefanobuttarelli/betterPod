import CryptoKit
import Foundation

actor DeviceArtworkCache {
    static let shared = DeviceArtworkCache()
    private static let maximumImageBytes = 8 * 1024 * 1024
    private static let maximumCacheBytes = 64 * 1024 * 1024
    private static let maximumEntries = 128
    private let cacheDirectory: URL?

    init(cacheDirectory: URL? = nil) {
        self.cacheDirectory = cacheDirectory
    }

    private static var defaultDirectory: URL? {
        let bundleID = Bundle.main.bundleIdentifier ?? "xyz.betterpod.share"
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent(bundleID, isDirectory: true)
            .appendingPathComponent("WiFiArtwork", isDirectory: true)
    }

    // Called by the artwork worker. A zero-byte file represents a confirmed
    // absent cover. A missing or unreadable cache entry goes back to the device.
    func cover(_ session: LanSession, path: String, version: String?) throws -> Data? {
        guard let libraryID = session.catalogLibraryID, let version,
              let directory = cacheDirectory ?? Self.defaultDirectory else {
            return try LanEngine.cover(session, path: path)
        }
        let key = SHA256.hash(data: Data("\(libraryID)\0\(path)\0\(version)".utf8))
            .map { String(format: "%02x", $0) }.joined()
        let entry = directory.appendingPathComponent(key)
        let manager = FileManager.default
        let values = try? entry.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        if values?.isRegularFile == true, let size = values?.fileSize, size <= Self.maximumImageBytes,
           let cached = try? Data(contentsOf: entry), cached.count == size {
            try? manager.setAttributes([.modificationDate: Date()], ofItemAtPath: entry.path)
            return cached.isEmpty ? nil : cached
        }

        let data = try LanEngine.cover(session, path: path)
        if (data?.count ?? 0) <= Self.maximumImageBytes {
            try? manager.createDirectory(at: directory, withIntermediateDirectories: true)
            if (try? (data ?? Data()).write(to: entry, options: .atomic)) != nil {
                Self.trim(directory, keeping: entry)
            }
        }
        return data
    }

    private static func trim(_ directory: URL, keeping entry: URL) {
        let manager = FileManager.default
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        let files = (try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys),
                                                      options: .skipsHiddenFiles)) ?? []
        let cached = files.compactMap { file -> (url: URL, size: Int, date: Date)? in
            guard let values = try? file.resourceValues(forKeys: keys), values.isRegularFile == true,
                  let size = values.fileSize else { return nil }
            return (file, size, values.contentModificationDate ?? .distantPast)
        }.sorted { $0.date < $1.date }
        var count = cached.count
        var bytes = cached.reduce(0) { $0 + $1.size }
        for file in cached where count > maximumEntries || bytes > maximumCacheBytes {
            guard file.url != entry, (try? manager.removeItem(at: file.url)) != nil else { continue }
            count -= 1
            bytes -= file.size
        }
    }
}
