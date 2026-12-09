import Combine
import Foundation
import MediaPlayer

/// Keeps the system's Now Playing controls connected to the active Wi-Fi queue.
@MainActor
final class PlaybackMediaCommands {
    private enum Action: Sendable {
        case play, pause, toggle, previous, next, stop, seek
    }

    private struct PublishedState {
        let itemGeneration: Int
        let track: DevicePlayback.Track
        let duration: Double?
        let playing: Bool
        let rate: Double
        let position: Double
        let uptime: TimeInterval

        func matches(_ current: Self) -> Bool {
            guard itemGeneration == current.itemGeneration, track == current.track, duration == current.duration,
                  playing == current.playing, rate == current.rate else { return false }
            let projectedPosition = position + (current.uptime - uptime) * rate
            // The system advances elapsed time from the supplied rate. Only
            // reset its clock after a discontinuity or when playback changes.
            return abs(projectedPosition - current.position) < (rate == 0 ? 0.001 : 0.6)
        }
    }

    private weak var playback: DevicePlayback?
    private var observation: AnyCancellable?
    private let center = MPRemoteCommandCenter.shared()
    private var bindings: PlaybackCommandBindings?
    private var lastPublished: PublishedState?

    init(playback: DevicePlayback) {
        self.playback = playback
        observation = playback.objectWillChange.sink { [weak self] _ in
            // The notification precedes the property change.
            Task { @MainActor [weak self] in self?.synchronize() }
        }
        synchronize()
    }

    private func synchronize(force: Bool = false) {
        guard let playback, let track = playback.track, playback.error == nil else {
            bindings = nil
            lastPublished = nil
            return
        }

        if bindings == nil { installBindings() }
        setEnabled(playback.canGoPrevious, for: center.previousTrackCommand)
        setEnabled(playback.canGoNext, for: center.nextTrackCommand)
        setEnabled(playback.duration != nil, for: center.changePlaybackPositionCommand)

        let state = PublishedState(itemGeneration: playback.itemGeneration, track: track,
                                   duration: playback.duration, playing: playback.isPlaying,
                                   rate: playback.isPlaying && !playback.isLoading ? 1 : 0,
                                   position: playback.position, uptime: ProcessInfo.processInfo.systemUptime)
        guard force || lastPublished?.matches(state) != true else { return }
        let infoCenter = MPNowPlayingInfoCenter.default()
        var metadata: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: state.position,
            MPNowPlayingInfoPropertyPlaybackRate: state.rate,
        ]
        if !track.artist.isEmpty { metadata[MPMediaItemPropertyArtist] = track.artist }
        if !track.album.isEmpty { metadata[MPMediaItemPropertyAlbumTitle] = track.album }
        if let duration = state.duration { metadata[MPMediaItemPropertyPlaybackDuration] = duration }
        infoCenter.nowPlayingInfo = metadata
        if lastPublished?.playing != state.playing || lastPublished?.rate != state.rate ||
            lastPublished?.itemGeneration != state.itemGeneration {
            infoCenter.playbackState = state.playing ? .playing : .paused
        }
        lastPublished = state
    }

    private func installBindings() {
        let bindings = PlaybackCommandBindings()
        self.bindings = bindings
        bind(center.playCommand, to: .play, in: bindings)
        bind(center.pauseCommand, to: .pause, in: bindings)
        bind(center.togglePlayPauseCommand, to: .toggle, in: bindings)
        bind(center.previousTrackCommand, to: .previous, in: bindings)
        bind(center.nextTrackCommand, to: .next, in: bindings)
        bind(center.stopCommand, to: .stop, in: bindings)
        bind(center.changePlaybackPositionCommand, to: .seek, in: bindings)
    }

    private func bind(_ command: MPRemoteCommand, to action: Action, in bindings: PlaybackCommandBindings) {
        let id = bindings.id
        let handler: @Sendable (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus = { [weak self] event in
            guard self != nil else { return .noActionableNowPlayingItem }
            let position = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime
            if action == .seek, position?.isFinite != true { return .commandFailed }
            Task { @MainActor [weak self] in
                guard let self, self.bindings?.id == id else { return }
                self.perform(action, position: position)
            }
            return .success
        }
        let target = command.addTarget(handler: handler)
        bindings.targets.append((command, target))
        command.isEnabled = true
    }

    private func perform(_ action: Action, position: Double?) {
        guard let playback, playback.track != nil, playback.error == nil else { return }
        switch action {
        case .play: playback.resume()
        case .pause: playback.pause()
        case .toggle: playback.togglePause()
        case .previous: playback.previous()
        case .next: playback.next()
        case .stop: playback.stop()
        case .seek:
            if let position { playback.seek(to: position) }
        }
        synchronize(force: action == .seek)
    }

    private func setEnabled(_ enabled: Bool, for command: MPRemoteCommand) {
        if command.isEnabled != enabled { command.isEnabled = enabled }
    }
}

/// The system retains block targets until they are explicitly removed.
private final class PlaybackCommandBindings {
    let id = UUID()
    var targets: [(command: MPRemoteCommand, target: Any)] = []

    deinit {
        for (command, target) in targets {
            command.isEnabled = false
            command.removeTarget(target)
        }
        let infoCenter = MPNowPlayingInfoCenter.default()
        infoCenter.playbackState = .stopped
        infoCenter.nowPlayingInfo = nil
    }
}
