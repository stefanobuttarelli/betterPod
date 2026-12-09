import AVFoundation
import Combine
import Foundation

@MainActor
final class DevicePlayback: ObservableObject {
    @Published private(set) var title: String?
    @Published private(set) var isLoading = false
    @Published private(set) var isPlaying = false
    @Published private(set) var position = 0.0
    @Published private(set) var duration: Double?
    @Published private(set) var error: String?

    private let player = AVPlayer()
    private var generation = 0
    private var preparation: Task<Void, Never>?
    private var loader: DeviceAudioLoader?
    private var observations: [NSKeyValueObservation] = []
    private var notifications: [NSObjectProtocol] = []
    private var timeObserver: Any?
    private var pendingSeek: UUID?
    private var ended = false

    func play(
        path: String,
        title: String,
        info: @escaping @Sendable () async throws -> DeviceAudioInfo,
        fetch: @escaping @Sendable (String, DeviceAudioInfo, Int64, Int) async throws -> Data
    ) {
        stop()
        self.title = title
        isLoading = true
        isPlaying = true
        let epoch = generation
        preparation = Task { [weak self] in
            do {
                let audio = try await info()
                guard let self, generation == epoch, !Task.isCancelled else { return }
                preparation = nil
                try install(path: path, info: audio, fetch: fetch, epoch: epoch)
            } catch {
                guard !Task.isCancelled else { return }
                self?.fail(error.localizedDescription, epoch: epoch)
            }
        }
    }

    func togglePause() {
        guard title != nil else { return }
        if isPlaying {
            isPlaying = false
            player.pause()
        } else {
            if ended || duration == position { seek(to: 0) }
            isPlaying = true
            player.play()
        }
        updateStatus(epoch: generation)
    }

    func seek(to seconds: Double) {
        guard let duration, seconds.isFinite else { return }
        let target = min(max(seconds, 0), duration)
        let request = UUID()
        let epoch = generation
        ended = false
        pendingSeek = request
        position = target
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600)) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == epoch, self.pendingSeek == request else { return }
                self.pendingSeek = nil
            }
        }
    }

    func dismissError() {
        error = nil
    }

    func stop() {
        generation += 1
        preparation?.cancel()
        preparation = nil
        loader?.invalidate()
        observations.removeAll()
        notifications.forEach { NotificationCenter.default.removeObserver($0) }
        notifications.removeAll()
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
            self.timeObserver = nil
        }
        player.pause()
        player.replaceCurrentItem(with: nil)
        loader = nil
        title = nil
        isPlaying = false
        isLoading = false
        position = 0
        duration = nil
        error = nil
        pendingSeek = nil
        ended = false
    }

    deinit {
        preparation?.cancel()
        loader?.invalidate()
        notifications.forEach { NotificationCenter.default.removeObserver($0) }
        if let timeObserver { player.removeTimeObserver(timeObserver) }
    }

    private func install(
        path: String,
        info: DeviceAudioInfo,
        fetch: @escaping DeviceAudioLoader.Fetch,
        epoch: Int
    ) throws {
        guard info.size > 0 else { throw LibraryError("This betterPod track is empty.") }
        guard let contentType = Self.contentType(for: info.format),
              let url = URL(string: "betterpod-audio://device/track.\(info.format)") else {
            throw LibraryError(Self.formatError(info.format))
        }
        let loader = DeviceAudioLoader(path: path, info: info, contentType: contentType, fetch: fetch) { [weak self] error in
            Task { @MainActor in
                self?.fail(error.localizedDescription, epoch: epoch)
            }
        }
        self.loader = loader
        let asset = AVURLAsset(url: url)
        asset.resourceLoader.setDelegate(loader, queue: loader.queue)
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 8
        player.replaceCurrentItem(with: item)
        observations = [
            item.observe(\.status, options: [.initial, .new]) { [weak self] _, _ in
                Task { @MainActor in self?.updateStatus(epoch: epoch) }
            },
            item.observe(\.duration, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.updateStatus(epoch: epoch) }
            },
            player.observe(\.timeControlStatus, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.updateStatus(epoch: epoch) }
            },
        ]
        let center = NotificationCenter.default
        notifications = [
            center.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.finish(epoch: epoch) }
            },
            center.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.fail(Self.formatError(info.format), epoch: epoch) }
            },
        ]
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 4), queue: .main) { [weak self] time in
            Task { @MainActor in
                guard let self, self.generation == epoch, self.pendingSeek == nil,
                      !self.ended, time.seconds.isFinite else { return }
                self.position = max(0, time.seconds)
            }
        }
        if isPlaying { player.play() }
    }

    private func updateStatus(epoch: Int) {
        guard generation == epoch, let item = player.currentItem else { return }
        if item.status == .failed {
            fail(Self.formatError(loader?.info.format ?? ""), epoch: epoch)
            return
        }
        let length = item.duration.seconds
        if length.isFinite && length > 0 { duration = length }
        isLoading = item.status == .unknown || (isPlaying && player.timeControlStatus == .waitingToPlayAtSpecifiedRate)
    }

    private func finish(epoch: Int) {
        guard generation == epoch else { return }
        ended = true
        isPlaying = false
        isLoading = false
        if let duration { position = duration }
    }

    private func fail(_ message: String, epoch: Int) {
        guard generation == epoch else { return }
        stop()
        error = message
    }

    private static func contentType(for format: String) -> String? {
        switch format {
        case "mp3": return "public.mp3"
        case "flac": return "org.xiph.flac"
        case "m4a", "m4b": return AVFileType.m4a.rawValue
        case "aac": return "public.aac-audio"
        case "wav": return AVFileType.wav.rawValue
        case "aif", "aiff": return AVFileType.aiff.rawValue
        case "ogg", "oga", "opus": return "org.xiph.ogg-audio"
        default: return nil
        }
    }

    private static func formatError(_ format: String) -> String {
        if format.isEmpty { return "This Mac couldn’t play the betterPod track." }
        return "This Mac couldn’t play the \(format.uppercased()) track from betterPod."
    }
}

// AVFoundation controls which ranges are needed for buffering and seeking.
// Each request delivers bounded chunks through the encrypted library session.
private final class DeviceAudioLoader: NSObject, AVAssetResourceLoaderDelegate, @unchecked Sendable {
    typealias Fetch = @Sendable (String, DeviceAudioInfo, Int64, Int) async throws -> Data

    private static let maxRangeSize: Int64 = 256 * 1024

    let queue = DispatchQueue(label: "xyz.betterpod.audio-loader", qos: .userInitiated)
    let info: DeviceAudioInfo
    private let path: String
    private let contentType: String
    private let fetch: Fetch
    private let onFailure: @Sendable (Error) -> Void
    private var requests: [ObjectIdentifier: Task<Void, Never>] = [:]
    private var invalidated = false

    init(
        path: String,
        info: DeviceAudioInfo,
        contentType: String,
        fetch: @escaping Fetch,
        onFailure: @escaping @Sendable (Error) -> Void
    ) {
        self.path = path
        self.info = info
        self.contentType = contentType
        self.fetch = fetch
        self.onFailure = onFailure
    }

    func invalidate() {
        // A new track can replace the console's open file as soon as this returns.
        queue.sync {
            invalidated = true
            requests.values.forEach { $0.cancel() }
            requests.removeAll()
        }
    }

    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader,
        shouldWaitForLoadingOfRequestedResource request: AVAssetResourceLoadingRequest
    ) -> Bool {
        guard !invalidated else { return false }
        if let content = request.contentInformationRequest {
            if let allowed = content.allowedContentTypes, !allowed.isEmpty, !allowed.contains(contentType) {
                request.finishLoading(with: LibraryError("This Mac doesn’t support the \(info.format.uppercased()) audio format."))
                return true
            }
            content.contentType = contentType
            content.contentLength = info.size
            content.isByteRangeAccessSupported = true
        }
        guard let dataRequest = request.dataRequest else {
            request.finishLoading()
            return true
        }
        let start = dataRequest.requestedOffset
        guard start >= 0, start <= info.size, dataRequest.requestedLength >= 0 else {
            request.finishLoading(with: LibraryError("Invalid playback byte range."))
            return true
        }
        let end = dataRequest.requestsAllDataToEndOfResource
            ? info.size
            : start + min(Int64(dataRequest.requestedLength), info.size - start)
        let offset = max(start, dataRequest.currentOffset)
        let id = ObjectIdentifier(request)
        requests[id] = Task {
            var next = offset
            do {
                while next < end {
                    try Task.checkCancellation()
                    let length = Int(min(Self.maxRangeSize, end - next))
                    let data = try await fetch(path, info, next, length)
                    try Task.checkCancellation()
                    guard data.count == length else {
                        throw LibraryError("betterPod returned an incomplete audio range.")
                    }
                    guard await respond(data, to: dataRequest, id: id) else { return }
                    next += Int64(data.count)
                }
                finish(request, id: id)
            } catch {
                if !Task.isCancelled { finish(request, id: id, error: error) }
            }
        }
        return true
    }

    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader,
        didCancel request: AVAssetResourceLoadingRequest
    ) {
        requests.removeValue(forKey: ObjectIdentifier(request))?.cancel()
    }

    private func respond(_ data: Data, to request: AVAssetResourceLoadingDataRequest, id: ObjectIdentifier) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                guard self.requests[id] != nil else {
                    continuation.resume(returning: false)
                    return
                }
                request.respond(with: data)
                continuation.resume(returning: true)
            }
        }
    }

    private func finish(_ request: AVAssetResourceLoadingRequest, id: ObjectIdentifier, error: Error? = nil) {
        queue.async {
            guard self.requests.removeValue(forKey: id) != nil else { return }
            if let error {
                self.onFailure(error)
                request.finishLoading(with: error)
            } else {
                request.finishLoading()
            }
        }
    }
}
