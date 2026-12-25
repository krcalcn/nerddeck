import AppKit
import NerdDeckCore

/// A problem worded for the person using the board.
public struct ActionFailure: Error, Equatable {
    public let message: String
}

public final class ActionRunner: Sendable {
    private let logDirectory: URL
    private let toggleMic: @MainActor @Sendable () throws -> Void

    public init(logDirectory: URL, toggleMic: @escaping @MainActor @Sendable () throws -> Void) {
        self.logDirectory = logDirectory
        self.toggleMic = toggleMic
    }

    /// Returns when an app has opened or a script has ended.
    public func run(_ action: Action) async throws {
        switch action {
        case .app(let name): try await openApp(name)
        case .script(let path): try await runScript(path)
        case .shortcut(let combo): try press(combo)
        case .toggleMic: try await toggleMic()
        case .link(let url): try await open(url, inFront: false)
        case .spotify, .focus: assertionFailure("Dashboard handles these")
        }
    }

    private func openApp(_ name: String) async throws {
        guard let url = appURL(named: name) else {
            throw ActionFailure(message: "There is no app named \"\(name)\" in Applications.")
        }
        do {
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        } catch {
            throw ActionFailure(message: "\(name) did not open: \(error.localizedDescription)")
        }
    }

    /// Opens a link or an app.
    public func open(_ url: URL, inFront: Bool) async throws {
        guard NSWorkspace.shared.urlForApplication(toOpen: url) != nil else {
            throw ActionFailure(message: "No app on this Mac opens \"\(url.scheme ?? "")\" links.")
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = inFront
        do {
            _ = try await NSWorkspace.shared.open(url, configuration: configuration)
        } catch {
            throw ActionFailure(message: "The link did not open: \(error.localizedDescription)")
        }
    }

    private func runScript(_ path: String) async throws {
        let path = NSString(string: path).expandingTildeInPath
        let name = URL(filePath: path).lastPathComponent
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) else {
            throw ActionFailure(message: "\(path) does not exist.")
        }
        guard !isFolder.boolValue else {
            throw ActionFailure(message: "\(path) is a folder, not a script.")
        }
        guard FileManager.default.isExecutableFile(atPath: path) else {
            throw ActionFailure(message: "\(path) is not executable. Run chmod +x on it.")
        }

        let log: FileHandle
        do {
            try FileManager.default.createDirectory(at: logDirectory, withIntermediateDirectories: true)
            let file = logDirectory.appending(path: "\(name).log")
            try Data().write(to: file)
            log = try FileHandle(forWritingTo: file)
        } catch {
            throw ActionFailure(message: "Could not write the log for \(name): \(error.localizedDescription)")
        }
        defer { try? log.close() }

        let process = Process()
        process.executableURL = URL(filePath: "/bin/zsh")
        // A login shell, so scripts get the usual PATH. The path is an argument, never part of the command.
        process.arguments = ["-lc", "exec \"$0\"", path]
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = log
        process.standardError = log
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            process.terminationHandler = { _ in done.resume() }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                done.resume(throwing: ActionFailure(message: "\(name) did not start: \(error.localizedDescription)"))
            }
        }
        if process.terminationReason == .uncaughtSignal {
            throw ActionFailure(message: "\(name) was stopped by signal \(process.terminationStatus).")
        }
        if process.terminationStatus != 0 {
            throw ActionFailure(message: "\(name) exited with code \(process.terminationStatus).")
        }
    }

    private func press(_ combo: KeyCombo) throws {
        guard CGPreflightPostEventAccess() else {
            CGRequestPostEventAccess()
            throw ActionFailure(message: "Allow NerdDeck under System Settings > Privacy & Security > Accessibility.")
        }
        let source = CGEventSource(stateID: .hidSystemState)
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: combo.keyCode, keyDown: isDown)
            event?.flags = combo.flags
            event?.post(tap: .cghidEventTap)
        }
    }
}

extension KeyCombo {
    var flags: CGEventFlags {
        modifiers.reduce(into: []) { flags, modifier in
            switch modifier {
            case .command: flags.insert(.maskCommand)
            case .shift: flags.insert(.maskShift)
            case .option: flags.insert(.maskAlternate)
            case .control: flags.insert(.maskControl)
            }
        }
    }
}
