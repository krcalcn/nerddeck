import NerdDeckCore
import Foundation
import os

private let logger = Logger(subsystem: "io.github.krcalcn.nerddeck", category: "focus")

/// Turns macOS Focus on and off. Apps cannot do that themselves, so the user's own shortcuts do it.
@MainActor
public final class MacFocus {
    private let shortcuts: () -> FocusShortcuts?
    private let run: (String) async throws -> Void
    private var last: Task<Void, Never>?

    public private(set) var problem: String?

    /// - Parameter shortcuts: read at each change, so an edited config counts at once.
    public convenience init(shortcuts: @escaping () -> FocusShortcuts?) {
        self.init(shortcuts: shortcuts, run: { try await runShortcut($0) })
    }

    init(shortcuts: @escaping () -> FocusShortcuts?, run: @escaping (String) async throws -> Void) {
        self.shortcuts = shortcuts
        self.run = run
    }

    public func set(_ on: Bool) {
        guard let shortcuts = shortcuts() else {
            problem = nil
            return
        }
        let name = on ? shortcuts.on : shortcuts.off
        // One at a time, or a quick stop could overtake the start and leave Focus on.
        last = Task { [last, run] in
            await last?.value
            do {
                try await run(name)
                problem = nil
            } catch {
                problem = (error as? ActionFailure)?.message ?? error.localizedDescription
                logger.error("A Focus shortcut failed: \(self.problem ?? "", privacy: .private)")
            }
        }
    }

    /// Waits for the shortcuts that were started.
    func finish() async {
        await last?.value
    }
}

func runShortcut(_ name: String, with command: String = "/usr/bin/shortcuts") async throws {
    guard await output(of: command, ["run", "--", name], within: .seconds(20)) == nil else { return }
    if let names = await output(of: command, ["list"], within: .seconds(5)), !names.contains(name) {
        throw ActionFailure(message: "There is no shortcut named \"\(name)\". Create it in the Shortcuts app.")
    }
    throw ActionFailure(message: "The shortcut \"\(name)\" did not work. Try it in the Shortcuts app.")
}

/// The lines the command printed, or nil if it failed or had to be stopped for taking too long.
func output(of command: String, _ arguments: [String], within limit: Duration) async -> [String]? {
    let process = Process()
    let printed = Pipe()
    process.executableURL = URL(filePath: command)
    process.arguments = arguments
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = printed
    process.standardError = FileHandle.nullDevice
    let ended = AsyncStream<Void>.makeStream()
    process.terminationHandler = { _ in ended.continuation.finish() }
    do {
        try process.run()
    } catch {
        return nil
    }
    let timeout = Task {
        try await Task.sleep(for: limit)
        process.terminate()
    }
    var lines: [String] = []
    do {
        for try await line in printed.fileHandleForReading.bytes.lines { lines.append(line) }
    } catch {
        logger.error("Could not read what a command printed: \(error.localizedDescription, privacy: .private)")
    }
    for await _ in ended.stream {}
    timeout.cancel()
    return process.terminationReason == .exit && process.terminationStatus == 0 ? lines : nil
}
