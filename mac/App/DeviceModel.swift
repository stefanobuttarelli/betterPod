import AppKit
import Combine
import Foundation

@MainActor
final class DeviceModel: ObservableObject {
    let library = LibraryModel()
    let playback: DevicePlayback
    private let mediaCommands: PlaybackMediaCommands
    private let catalog = DeviceCatalog()
    @Published var devices: [LanDevice] = []
    @Published var selectedDevice = ""
    @Published var code = ""
    @Published var manualHost = ""
    @Published var manualPort = ""
    @Published var useManualAddress = false
    @Published var discovering = false
    @Published var connecting = false
    @Published var connected = false
    @Published var progress = ""
    @Published var error: String?
    private var session: LanSession?
    private var generation = 0
    private var task: Task<Void, Never>?

    init() {
        let playback = DevicePlayback()
        self.playback = playback
        self.mediaCommands = PlaybackMediaCommands(playback: playback)
    }

    var busy: Bool { connecting || library.busy }
    var supportsAudioStreaming: Bool { session?.supportsAudioStreaming == true }
    var updatesBlocked: Bool { connected || busy || library.hasChanges }
    var validCode: Bool { code.filter(\.isNumber).count == 8 }

    func discover() {
        guard !discovering, !connecting else { return }
        discovering = true
        error = nil
        Task {
            do {
                let found = try await Task.detached(priority: .utility) { try LanEngine.discover() }.value
                devices = found
                if !found.contains(where: { $0.id == selectedDevice }) { selectedDevice = found.first?.id ?? "" }
            } catch { self.error = error.localizedDescription }
            discovering = false
        }
    }

    func connect() {
        guard !busy, validCode, library.confirmDiscard() else { return }
        let device: LanDevice
        if useManualAddress {
            guard !manualHost.trimmingCharacters(in: .whitespaces).isEmpty else {
                error = "Enter the local IP address shown on betterPod."
                return
            }
            guard let port = Int(manualPort), (1...65535).contains(port) else {
                error = "Enter the port shown on betterPod."
                return
            }
            device = LanDevice(id: "", name: "betterPod", host: manualHost.trimmingCharacters(in: .whitespaces), port: port)
        } else {
            guard let selected = devices.first(where: { $0.id == selectedDevice }) else {
                error = "Find your betterPod on Wi-Fi, or enter its local address."
                return
            }
            device = selected
        }
        generation += 1
        let epoch = generation
        let enteredCode = code, name = Host.current().localizedName ?? "Mac"
        error = nil
        connecting = true
        progress = "Checking the connection code…"
        task = Task {
            do {
                let joined = try await Task.detached(priority: .userInitiated) { try LanEngine.connect(device: device, code: enteredCode, name: name) }.value
                guard generation == epoch, !Task.isCancelled else {
                    LanEngine.disconnect(joined)
                    return
                }
                session = joined
                code = ""
                progress = "Reading the betterPod library…"
                let loaded = try await readAll(joined, epoch: epoch)
                guard generation == epoch, !Task.isCancelled else { return }
                session = loaded.session
                library.showRemote(loaded.session, records: loaded.records)
                connected = true
                connecting = false
                progress = ""
            } catch {
                guard generation == epoch else { return }
                if let session { LanEngine.disconnect(session) }
                session = nil
                connected = false
                connecting = false
                progress = ""
                self.error = error.localizedDescription
            }
        }
    }

    func refresh() {
        guard connected, !busy, let session, library.confirmDiscard() else { return }
        let epoch = generation
        library.busy = true
        error = nil
        progress = "Refreshing the betterPod library…"
        task = Task {
            do {
                let loaded = try await readAll(session, epoch: epoch)
                guard epoch == generation, !Task.isCancelled else { return }
                self.session = loaded.session
                library.showRemote(loaded.session, records: loaded.records)
            } catch {
                guard epoch == generation else { return }
                self.error = error.localizedDescription
                library.remoteNeedsReload = true
            }
            library.busy = false
            progress = ""
        }
    }

    func play(_ track: LibraryDraft) {
        guard connected, !busy, let session, session.supportsAudioStreaming else { return }
        let rows = library.visibleTracks
        guard let start = rows.firstIndex(where: { $0.id == track.id }) else { return }
        let queue = rows.map { row in
            DevicePlayback.Track(path: row.original.path, title: row.sortTitle,
                                 artist: row[.artist].trimmingCharacters(in: .whitespacesAndNewlines),
                                 album: row.effectiveAlbum.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        playback.play(queue, startingAt: start, info: { path in
            try await LanEngine.audioInfo(session, path: path)
        }, fetch: { path, info, offset, length in
            try await LanEngine.audioRange(session, path: path, info: info, offset: offset, length: length)
        })
    }

    private func readAll(_ session: LanSession, epoch: Int) async throws -> (session: LanSession, records: [LibraryRecord]) {
        try await catalog.synchronize(session) { [weak self] completed, total in
            await self?.showCatalogProgress(completed, total: total, epoch: epoch)
        }
    }

    private func showCatalogProgress(_ completed: Int, total: Int, epoch: Int) {
        guard generation == epoch, !Task.isCancelled else { return }
        progress = "Reading tracks · \(completed) of \(total)"
    }

    func disconnect(askToDiscard: Bool = true) {
        guard !library.busy else { return }
        if askToDiscard && !library.confirmDiscard() { return }
        generation += 1
        task?.cancel()
        task = nil
        playback.stop()
        if let session { LanEngine.disconnect(session) }
        session = nil
        connected = false
        connecting = false
        progress = ""
        code = ""
        library.remoteDisconnected()
        if askToDiscard { library.discardRemoteDrafts() }
    }

    func shutdown() {
        generation += 1
        task?.cancel()
        playback.stop()
        if let session { LanEngine.disconnect(session) }
        session = nil
    }
}
