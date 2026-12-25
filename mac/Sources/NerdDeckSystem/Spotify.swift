import AppKit
import NerdDeckCore

/// Follows what Spotify plays and controls it. Following never opens Spotify.
@MainActor
public final class Spotify: NSObject {
    private let isRunning: () -> Bool
    private let runScript: (String) async throws -> String
    private var lastSong: SongView?

    public var song: SongView {
        if !isRunning() { lastSong = nil }
        return lastSong ?? SongView()
    }

    public convenience override init() {
        self.init(
            notification: .init("com.spotify.client.PlaybackStateChanged"),
            isRunning: { !NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").isEmpty },
            runScript: runAppleScript
        )
    }

    init(notification: Notification.Name, isRunning: @escaping () -> Bool, runScript: @escaping (String) async throws -> String) {
        self.isRunning = isRunning
        self.runScript = runScript
        super.init()
        // Without this behavior macOS holds notifications back while NerdDeck is not the front app.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(playbackChanged), name: notification, object: nil, suspensionBehavior: .deliverImmediately
        )
    }

    /// Call once at start, because Spotify only announces changes.
    public func askForSong() async {
        guard isRunning() else { return }
        let answer = try? await runScript(spotifyCommand(
            "to return (player state as text) & linefeed & (artist of current track) & linefeed & (name of current track)"
        ))
        guard let answer, lastSong == nil else { return }
        let lines = answer.components(separatedBy: "\n")
        guard lines.count >= 3 else { return }
        lastSong = songView(from: ["Player State": lines[0].capitalized, "Artist": lines[1], "Name": lines[2]])
    }

    /// Plays or pauses, or skips to the next song if the button was held.
    public func press(hold: Bool) async throws {
        _ = try await runScript(spotifyCommand(hold ? "to next track" : "to playpause"))
    }

    @objc nonisolated private func playbackChanged(_ notification: Notification) {
        let song = songView(from: notification.userInfo ?? [:])
        Task { @MainActor in lastSong = song }
    }
}

func songView(from info: [AnyHashable: Any]) -> SongView {
    guard let state = info["Player State"] as? String, state == "Playing" || state == "Paused",
          let name = info["Name"] as? String, !name.isEmpty
    else { return SongView() }
    let artist = info["Artist"] as? String ?? ""
    return SongView(text: artist.isEmpty ? name : "\(artist) - \(name)", playing: state == "Playing")
}

private func spotifyCommand(_ command: String) -> String {
    "with timeout of 20 seconds\ntell application \"Spotify\" \(command)\nend timeout"
}

func spotifyFailure(_ errorText: String) -> ActionFailure {
    ActionFailure(message: errorText.contains("(-1743)")
        ? "Allow NerdDeck to control Spotify under System Settings > Privacy & Security > Automation."
        : "Spotify did not respond.")
}

/// Runs in its own process, so a slow answer cannot hold up the board.
@Sendable func runAppleScript(_ script: String) async throws -> String {
    let process = Process()
    let output = Pipe(), errors = Pipe()
    process.executableURL = URL(filePath: "/usr/bin/osascript")
    process.arguments = ["-e", script]
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = output
    process.standardError = errors
    try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
        process.terminationHandler = { _ in done.resume() }
        do {
            try process.run()
        } catch {
            process.terminationHandler = nil
            done.resume(throwing: error)
        }
    }
    // Both are far shorter than what a pipe holds, so they can be read after the end.
    let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    guard process.terminationStatus == 0 else {
        throw spotifyFailure(String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
    }
    return text
}
