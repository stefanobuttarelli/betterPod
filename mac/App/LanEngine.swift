import Foundation

struct LanDevice: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let host: String
    let port: Int
}

struct LanSession: Sendable {
    let id: Int
    let name: String
    var supportsAlbumJoining = false
    var supportsAudioStreaming = false
    var catalogLibraryID: String? = nil
}

struct LanDiscovery: Decodable {
    let devices: [LanDevice]?
    let error: String?
}

private struct LanConnected: Decodable {
    let id: Int?
    let name: String?
    let error: String?
}

struct LanCatalogEntry: Decodable, Equatable, Sendable {
    let path: String
    let version: String
}

struct LanPage: Decodable, Sendable {
    let tracks: [LibraryRecord]?
    let total: Int?
    let revision: String?
    let error: String?
    let nextOffset: Int?
    var capabilities: [String]? = nil
    var libraryId: String? = nil
    var entries: [LanCatalogEntry]? = nil
    var skipped: [String]? = nil
}

private struct LanCover: Decodable {
    let cover: Data?
    let error: String?
}

struct DeviceAudioInfo: Sendable {
    let size: Int64
    let modified: Int64
    let format: String
}

private struct LanAudioInfo: Decodable {
    let size: Int64?
    let modified: Int64?
    let format: String?
    let error: String?
}

private struct LanAudioRange: Decodable {
    let data: Data?
    let error: String?
}

// Keep audio calls ordered across a track change. The console keeps one open
// track per session, so a cancelled request must not run after the next track opens.
private actor LanAudioWorker {
    static let shared = LanAudioWorker()

    func run<T: Sendable>(_ operation: @Sendable () throws -> T) throws -> T {
        try Task.checkCancellation()
        return try operation()
    }
}

struct LanSaveOutcome {
    let result: LibrarySaveResult
    let requiresReload: Bool
}

enum LanEngine {
    static let libraryPageSize = 256

    private static func response(_ call: () -> UnsafeMutablePointer<CChar>?) throws -> Data {
        guard let pointer = call() else { throw LibraryError("The Wi-Fi connection did not respond.") }
        defer { BPFree(pointer) }
        return Data(String(cString: pointer).utf8)
    }

    static func discover() throws -> [LanDevice] {
        let result = try JSONDecoder().decode(LanDiscovery.self, from: response { BPLanDiscover() })
        if let error = result.error { throw LibraryError(error) }
        return result.devices ?? []
    }

    static func connect(device: LanDevice, code: String, name: String) throws -> LanSession {
        let data = try JSONSerialization.data(withJSONObject: ["host": device.host, "port": device.port,
                                                               "deviceID": device.id, "code": code, "name": name])
        let result = try String(decoding: data, as: UTF8.self).withCString { string in
            try JSONDecoder().decode(LanConnected.self, from: response {
                BPLanConnect(UnsafeMutablePointer(mutating: string))
            })
        }
        if let error = result.error { throw LibraryError(error) }
        guard let id = result.id, id > 0 else { throw LibraryError("The betterPod connection could not be opened.") }
        return LanSession(id: id, name: result.name ?? device.name)
    }

    static func disconnect(_ session: LanSession) { BPLanDisconnect(Int32(session.id)) }

    static func request<T: Decodable>(_ session: LanSession, object: [String: Any], as type: T.Type) throws -> T {
        try request(session, data: JSONSerialization.data(withJSONObject: object), as: type)
    }

    private static func request<T: Decodable>(_ session: LanSession, data: Data, as type: T.Type) throws -> T {
        try String(decoding: data, as: UTF8.self).withCString { string in
            try JSONDecoder().decode(type, from: response {
                BPLanRequest(Int32(session.id), UnsafeMutablePointer(mutating: string))
            })
        }
    }

    static func page(_ session: LanSession, offset: Int, catalog: Bool = false, includeRecords: Bool = false) throws -> LanPage {
        var object: [String: Any] = ["op": "list", "offset": offset, "limit": libraryPageSize]
        if catalog { object["catalog"] = true }
        if includeRecords { object["includeRecords"] = true }
        let result = try request(session, object: object, as: LanPage.self)
        if let error = result.error { throw LibraryError(error) }
        return result
    }

    static func readCatalog(_ session: LanSession, paths: [String]) throws -> LanPage {
        let result = try request(session, object: ["op": "read", "catalog": true, "paths": paths], as: LanPage.self)
        if let error = result.error { throw LibraryError(error) }
        return result
    }

    static func read(_ session: LanSession, paths: [String]) throws -> LibraryReadResult {
        var tracks: [LibraryRecord] = []
        var skipped: [String] = []
        for offset in stride(from: 0, to: paths.count, by: libraryPageSize) {
            let batch = Array(paths[offset..<min(paths.count, offset + libraryPageSize)])
            let result = try request(session, object: ["op": "read", "paths": batch], as: LibraryReadResult.self)
            if let error = result.error { throw LibraryError(error) }
            tracks += (result.tracks ?? []).map { record in
                var record = record
                record.catalogVersion = nil
                return record
            }
            skipped += result.skipped ?? []
        }
        return LibraryReadResult(tracks: tracks, skipped: skipped, error: nil)
    }

    static func cover(_ session: LanSession, path: String) throws -> Data? {
        let result = try request(session, object: ["op": "cover", "path": path], as: LanCover.self)
        if let error = result.error { throw LibraryError(error) }
        return result.cover
    }

    static func audioInfo(_ session: LanSession, path: String) async throws -> DeviceAudioInfo {
        try await LanAudioWorker.shared.run {
            let result = try request(session, object: ["op": "audio-info", "path": path], as: LanAudioInfo.self)
            if let error = result.error { throw LibraryError(error) }
            guard let size = result.size, size > 0, let modified = result.modified,
                  let format = result.format, !format.isEmpty else {
                throw LibraryError("betterPod returned unreadable audio information.")
            }
            return DeviceAudioInfo(size: size, modified: modified, format: format)
        }
    }

    static func audioRange(_ session: LanSession, path: String, info: DeviceAudioInfo, offset: Int64, length: Int) async throws -> Data {
        try await LanAudioWorker.shared.run {
            guard offset >= 0, offset <= info.size, (1...256 * 1024).contains(length) else {
                throw LibraryError("The requested audio range is invalid.")
            }
            let result = try request(session, object: [
                "op": "audio-range", "path": path, "size": info.size, "modified": info.modified,
                "offset": offset, "length": length,
            ], as: LanAudioRange.self)
            if let error = result.error { throw LibraryError(error) }
            guard let data = result.data, Int64(data.count) == min(Int64(length), info.size - offset) else {
                throw LibraryError("betterPod returned an incomplete audio range.")
            }
            return data
        }
    }

    // Covers can occupy most of a frame. Split by encoded size and never retry
    // a request after a broken connection: its writes may already have landed.
    static func save(_ session: LanSession, request data: Data) throws -> LanSaveOutcome {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let changes = object["tracks"] as? [[String: Any]] else {
            throw LibraryError("The selected changes could not be prepared.")
        }
        var batches: [[[String: Any]]] = []
        var batch: [[String: Any]] = []
        var size = 64
        for change in changes {
            let bytes = try JSONSerialization.data(withJSONObject: change).count + 1
            guard bytes < 15 * 1024 * 1024 else { throw LibraryError("A track's metadata is too large to send. Choose a smaller cover.") }
            if !batch.isEmpty && (size + bytes > 15 * 1024 * 1024 || batch.count == 50) {
                batches.append(batch)
                batch = []
                size = 64
            }
            batch.append(change)
            size += bytes
        }
        if !batch.isEmpty { batches.append(batch) }
        var saved: [String] = []
        var joined: [String] = []
        var failures: [LibrarySaveFailure] = []
        var warnings: [String] = []
        for (index, batch) in batches.enumerated() {
            do {
                let result = try request(session, object: ["op": "save", "tracks": batch], as: LibrarySaveResult.self)
                if let error = result.error { throw LibraryError(error) }
                saved += result.saved ?? []
                joined += result.joined ?? []
                failures += result.failures ?? []
                warnings += result.warnings ?? []
            } catch {
                let explanation = "The connection was interrupted. This batch may already have been saved. Reconnect and reload before trying again. " + error.localizedDescription
                for pending in batches[index...].flatMap({ $0 }) {
                    failures.append(LibrarySaveFailure(path: pending["path"] as? String ?? "", error: explanation))
                }
                return LanSaveOutcome(result: LibrarySaveResult(saved: saved, failures: failures, error: nil, warnings: warnings, joined: joined), requiresReload: true)
            }
        }
        return LanSaveOutcome(result: LibrarySaveResult(saved: saved, failures: failures, error: nil, warnings: warnings, joined: joined), requiresReload: false)
    }
}
