import SwiftUI

/// betterPod over Wi-Fi: the connection form, then the player's library in
/// the same editor as the Mac's. Refresh and Disconnect sit in the header.
struct DeviceLibraryView: View {
    @ObservedObject var model: DeviceModel
    @ObservedObject var library: LibraryModel

    init(model: DeviceModel) {
        self.model = model
        self.library = model.library
    }

    var body: some View {
        VStack(spacing: 0) {
            if let error = model.error {
                PodBanner(text: error, isError: true) { model.error = nil }
            }
            if model.connected {
                connectedLibrary
            } else {
                connectionForm
            }
        }
    }

    private var playTrack: ((LibraryDraft) -> Void)? {
        guard model.supportsAudioStreaming else { return nil }
        return { model.play($0) }
    }

    private var connectedLibrary: some View {
        VStack(spacing: 0) {
            if library.remoteSession?.supportsAlbumJoining != true {
                PodBanner(text: "Update betterPod Rust to merge albums over Wi-Fi. Tags and covers can still be edited.")
            }
            if !model.supportsAudioStreaming {
                PodBanner(text: "Update betterPod on your player to stream music over Wi-Fi.")
            }
            if library.remoteNeedsReload {
                PodBanner(text: "Reload the library before saving: choose Refresh, or disconnect and connect again.", isError: true)
            }
            LibraryView(model: library, playTrack: playTrack)
        }
    }

    private var connectionForm: some View {
        VStack(spacing: 22) {
            Spacer()
            Image(systemName: "wifi").font(.system(size: 46, weight: .light)).foregroundStyle(Pod.accent)
            VStack(spacing: 6) {
                Text("Your betterPod library, on your Mac").font(.system(size: 19, weight: .bold))
                Text("On betterPod Rust, open Music → Wi-Fi Library and start a connection.\nKeep both on the same Wi-Fi network, then enter its eight-digit code.")
                    .font(.callout).foregroundStyle(Pod.secondaryText).multilineTextAlignment(.center)
            }
            PodCard {
                HStack {
                    PodSectionTitle("Nearby betterPods")
                    Spacer()
                    if model.discovering { ProgressView().controlSize(.small) }
                    Button("Find betterPod") { model.discover() }
                        .buttonStyle(PodButtonStyle(compact: true))
                        .disabled(model.discovering || model.connecting)
                }
                if !model.devices.isEmpty {
                    Picker("Device", selection: $model.selectedDevice) {
                        ForEach(model.devices) { device in Text("\(device.name) · \(device.host)").tag(device.id) }
                    }
                    .disabled(model.connecting)
                } else {
                    Text(model.discovering ? "Looking on your local network…" : "Start the connection on betterPod, then choose Find betterPod.")
                        .font(.callout).foregroundStyle(Pod.secondaryText)
                }
                HStack {
                    TextField("0000 0000", text: $model.code)
                        .textFieldStyle(.roundedBorder).font(.system(size: 24, weight: .semibold, design: .rounded).monospacedDigit())
                        .frame(width: 200).accessibilityLabel("Eight-digit connection code")
                        .onSubmit { model.connect() }
                        .disabled(model.connecting)
                    Spacer()
                    if model.connecting {
                        Button("Cancel") { model.disconnect(askToDiscard: false) }.buttonStyle(PodButtonStyle())
                    } else {
                        Button("Connect") { model.connect() }
                            .buttonStyle(PodButtonStyle(kind: .primary))
                            .disabled(!model.validCode)
                    }
                }
                DisclosureGroup("Enter a local address", isExpanded: $model.useManualAddress) {
                    HStack {
                        TextField("IP address", text: $model.manualHost).textFieldStyle(.roundedBorder)
                        TextField("Port", text: $model.manualPort).textFieldStyle(.roundedBorder).frame(width: 80)
                    }.padding(.top, 8).disabled(model.connecting)
                    Text("Use the address and port shown on betterPod if your network blocks discovery.")
                        .font(.caption).foregroundStyle(Pod.secondaryText).padding(.top, 4)
                }
                .font(.callout)
                .onChange(of: model.useManualAddress) { expanded in
                    if !expanded { model.manualHost = ""; model.manualPort = "" }
                }
                if model.connecting {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text(model.progress).font(.callout).foregroundStyle(Pod.secondaryText)
                    }
                }
            }
            .frame(width: 500)
            Text("Changes are saved to betterPod only when you choose Save Changes.\nThe connection stays inside your local network.")
                .font(.caption).foregroundStyle(Pod.secondaryText).multilineTextAlignment(.center)
            Spacer()
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Pod.panel)
    }
}

struct DevicePlaybackBar: View {
    @ObservedObject var playback: DevicePlayback

    var body: some View {
        VStack(spacing: 0) {
            if let error = playback.error {
                PodBanner(text: error, isError: true) { playback.dismissError() }
            }
            if let title = playback.title {
                HStack(spacing: 12) {
                    Button { playback.togglePause() } label: {
                        Label(playback.isPlaying ? "Pause" : "Resume",
                              systemImage: playback.isPlaying ? "pause.fill" : "play.fill")
                    }
                    .help(playback.isPlaying ? "Pause" : "Resume")
                    Button { playback.stop() } label: { Label("Stop", systemImage: "stop.fill") }
                        .help("Stop playback")
                    HStack(spacing: 7) {
                        Text(title).font(.callout.weight(.medium)).lineLimit(1).help(title)
                        Color.clear.frame(width: 14, height: 14).overlay {
                            if playback.isLoading {
                                ProgressView().controlSize(.small).accessibilityLabel("Loading audio")
                            }
                        }
                    }
                    if let duration = playback.duration, duration > 0 {
                        PlaybackPosition(playback: playback, duration: duration)
                    } else {
                        Spacer()
                    }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .padding(.horizontal, 14)
                .frame(height: 40)
            }
        }
        .background(Pod.strip)
        .overlay(alignment: .top) {
            if playback.title != nil || playback.error != nil { Pod.hairline.frame(height: 1) }
        }
    }
}

private struct PlaybackPosition: View {
    @ObservedObject var playback: DevicePlayback
    let duration: Double
    @State private var scrubbing = false
    @State private var scrubPosition = 0.0

    private var position: Double { min(scrubbing ? scrubPosition : playback.position, duration) }

    var body: some View {
        Text(formatTime(position)).frame(minWidth: 42, alignment: .trailing)
            .font(.caption.monospacedDigit()).foregroundStyle(Pod.secondaryText)
        Slider(value: Binding(get: { position }, set: { value in
            if scrubbing { scrubPosition = value } else { playback.seek(to: value) }
        }), in: 0...duration) {
            Text("Playback position")
        } onEditingChanged: { editing in
            if editing {
                scrubPosition = position
                scrubbing = true
            } else if scrubbing {
                scrubbing = false
                playback.seek(to: scrubPosition)
            }
        }
        .labelsHidden()
        .controlSize(.small)
        .frame(minWidth: 90)
        Text(formatTime(duration)).frame(minWidth: 42, alignment: .leading)
            .font(.caption.monospacedDigit()).foregroundStyle(Pod.secondaryText)
    }

    private func formatTime(_ seconds: Double) -> String {
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
