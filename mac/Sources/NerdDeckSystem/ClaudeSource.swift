import NerdDeckCore
import Foundation

/// Follows the Claude Code sessions on this Mac through the small files NerdDeck's hook writes, one per session.
@MainActor
public final class ClaudeSource {
    private static let forgetAfter: TimeInterval = 12 * 3600
    // Far more than the last few lines, and little enough to read every second.
    private static let tailLength: UInt64 = 4096
    private static let claudeApp = "com.anthropic.claudefordesktop"

    private let folder: URL
    private var shown: ClaudeSession?

    public var kind: ClaudeKind { shown?.state ?? .none }

    public init(folder: URL) {
        self.folder = folder
    }

    /// Call about once a second.
    public func refresh(now: Date) {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles
        )) ?? []
        let sessions = files.compactMap { file -> ClaudeSession? in
            guard let values = try? file.resourceValues(forKeys: keys), values.isRegularFile == true else { return nil }
            if let changed = values.contentModificationDate, now.timeIntervalSince(changed) > Self.forgetAfter {
                try? FileManager.default.removeItem(at: file)
                return nil
            }
            return tail(of: file).flatMap { claudeSession(id: file.lastPathComponent, lines: $0) }
        }
        shown = mostUrgent(sessions, now: now)
    }

    /// Clears what is shown, unless it is still working, and returns the app its session runs in.
    public func tap(now: Date) -> String? {
        guard let session = shown else { return nil }
        if session.state != .working {
            // Written to the session's own file, so it stays cleared after a restart.
            let line = "\(String(format: "%.6f", now.timeIntervalSince1970)) idle \(session.app ?? "-")\n"
            if let handle = try? FileHandle(forWritingTo: folder.appending(path: session.id)) {
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: Data(line.utf8))
                try? handle.close()
            }
            refresh(now: now)
        }
        return session.app ?? Self.claudeApp
    }

    private func tail(of file: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let length = try? handle.seekToEnd() else { return nil }
        try? handle.seek(toOffset: length > Self.tailLength ? length - Self.tailLength : 0)
        guard let data = try? handle.readToEnd() else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
}
