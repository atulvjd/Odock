import AppKit
import SwiftUI

private struct SpotifyReply: Sendable {
    var fields: [String] = []
    var numbers: [Double] = []
    var error: String?
}

@MainActor
final class SpotifyState: ObservableObject {
    static let shared = SpotifyState()
    @Published var title = "Spotify"
    @Published var artist = "Connect to see what’s playing"
    @Published var artwork: URL?
    @Published var playing = false
    @Published var duration: Double = 0
    @Published var position: Double = 0
    @Published var message: String?
    @Published var connected = UserDefaults.standard.bool(forKey: "spotifyWidgetConnected")
    @Published var running = false
    private var busy = false

    private nonisolated static func execute(_ source: String) -> SpotifyReply {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        var reply = SpotifyReply(error: error?[NSAppleScript.errorMessage] as? String)
        if let result, result.numberOfItems > 0 {
            for index in 1...result.numberOfItems {
                reply.fields.append(result.atIndex(index)?.stringValue ?? "")
                reply.numbers.append(result.atIndex(index)?.doubleValue ?? 0)
            }
        }
        return reply
    }
    func connect() { connected = true; UserDefaults.standard.set(true, forKey: "spotifyWidgetConnected"); refresh() }
    func open() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") else {
            message = "Install Spotify for Mac to use this widget."; return
        }
        NSWorkspace.shared.open(url)
    }
    func refresh() {
        running = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").isEmpty
        guard connected, running, !busy else {
            if !running { playing = false; title = "Spotify is closed"; artist = "Open Spotify to start listening"; artwork = nil; position = 0; duration = 0 }
            return
        }
        busy = true
        Task {
            let result = await Task.detached {
                Self.execute("""
                tell application "Spotify"
                    if player state is stopped then return {"Nothing playing", "Choose a track in Spotify", "", 0, 0, "stopped"}
                    return {name of current track, artist of current track, artwork url of current track, duration of current track, player position, player state as string}
                end tell
                """)
            }.value
            busy = false
            if let error = result.error { message = error; return }
            guard result.fields.count == 6 else { message = "Spotify did not return track information."; return }
            title = result.fields[0]
            artist = result.fields[1]
            artwork = URL(string: result.fields[2])
            let rawDuration = result.numbers[3]
            duration = rawDuration > 10000 ? rawDuration / 1000 : rawDuration
            position = result.numbers[4]
            playing = result.fields[5] == "playing"
            message = nil
        }
    }
    func command(_ command: String) {
        guard connected, running, !busy, ["playpause", "next track", "previous track"].contains(command) else { return }
        busy = true
        Task {
            let result = await Task.detached { Self.execute("tell application \"Spotify\" to " + command) }.value
            busy = false
            message = result.error
            if result.error == nil { refresh() }
        }
    }
}

struct SpotifyWidget: View {
    let tileSize: CGSize
    @ObservedObject private var spotify = SpotifyState.shared
    private var expanded: Bool { tileSize.height > 80 }
    var body: some View {
        VStack(alignment: .leading, spacing: expanded ? 9 : 3) {
            HStack(spacing: 9) {
                AsyncImage(url: spotify.artwork) { image in image.resizable().scaledToFill() } placeholder: {
                    ZStack { Color.green.opacity(0.18); Image(systemName: "music.note").foregroundStyle(.green) }
                }.frame(width: expanded ? 40 : 26, height: expanded ? 40 : 26).clipShape(RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 3) {
                    Text(spotify.title).font(.system(size: expanded ? 12 : 10, weight: .semibold)).lineLimit(1)
                    Text(spotify.artist).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            if spotify.connected && spotify.running && spotify.message == nil {
                if expanded {
                    ProgressView(value: min(spotify.position, max(1, spotify.duration)), total: max(1, spotify.duration)).tint(.green)
                }
                HStack {
                    playback("backward.end.fill", command: "previous track", label: "Previous track")
                    Spacer()
                    playback(spotify.playing ? "pause.fill" : "play.fill", command: "playpause", label: "Play or pause Spotify")
                    Spacer()
                    playback("forward.end.fill", command: "next track", label: "Next track")
                }
            } else if !spotify.running {
                Button("Open Spotify") { spotify.open() }.font(.caption2)
            } else if !spotify.connected {
                Button("Connect Spotify") { spotify.connect() }.font(.caption2)
            } else {
                Text("Allow Odock in Automation → Spotify").font(.system(size: 9)).lineLimit(2)
                Button("Automation settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
                }.font(.caption2)
            }
        }.padding(expanded ? 10 : 5)
        .frame(width: tileSize.width, height: tileSize.height)
        .background(LinearGradient(colors: [Color.green.opacity(0.18), Color.black.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(.green.opacity(0.15)))
        .clipped().help(spotify.message ?? "Spotify playback")
        .onAppear { spotify.refresh() }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in spotify.refresh() }
    }
    private func playback(_ symbol: String, command: String, label: String) -> some View {
        Button { spotify.command(command) } label: {
            Image(systemName: symbol).font(.system(size: expanded ? 13 : 10)).frame(minWidth: 20, minHeight: 18)
        }.buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
}
