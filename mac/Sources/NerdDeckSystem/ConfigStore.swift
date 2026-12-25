import NerdDeckCore
import Foundation

/// Reads the config file and notices edits to it. Keeps the last good config when an edit is broken,
/// or uses the starter one if there was none yet.
@MainActor
public final class ConfigStore {
    public let folder: URL
    public var file: URL { folder.appending(path: "config.json") }
    public private(set) var config: DeckConfig
    public private(set) var lastError: String?
    private var lastRead: Data?

    /// Creates the starter config if there is no config file yet.
    public init(folder: URL) {
        self.folder = folder
        config = (try? parseConfig(Data(starterConfig.utf8))) ?? DeckConfig(buttons: [])
        do {
            try createStarterIfMissing()
        } catch {
            lastError = "Could not create the config: \(error.localizedDescription)"
            return
        }
        _ = check()
    }

    /// Returns the new config if the file was edited in a way that changes something.
    public func check() -> DeckConfig? {
        guard let data = try? Data(contentsOf: file) else {
            lastRead = nil
            lastError = FileManager.default.fileExists(atPath: file.path)
                ? "The config file cannot be read." : "The config file is missing."
            return nil
        }
        guard data != lastRead else { return nil }
        lastRead = data
        do {
            let new = try parseConfig(data)
            lastError = nil
            guard new != config else { return nil }
            config = new
            return new
        } catch {
            lastError = (error as? ConfigError)?.message ?? error.localizedDescription
            return nil
        }
    }

    private func createStarterIfMissing() throws {
        let files = FileManager.default
        guard !files.fileExists(atPath: file.path) else { return }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(starterConfig.utf8).write(to: file)
    }
}

private let starterConfig = """
{
  "buttons": [
    { "label": "Mic", "action": { "type": "toggle-mic" } },
    { "label": "Spotify", "action": { "type": "spotify" } },
    { "label": "Focus", "action": { "type": "focus" } },
    { "label": "Confetti", "action": { "type": "link", "url": "raycast://confetti" } }
  ],
  "focusMinutes": 25,
  "calendars": [],
  "layout": "Today",
  "theme": "Midnight"
}

"""
