import NerdDeckCore
import Foundation
import os

private let logger = Logger(subsystem: "io.github.krcalcn.nerddeck", category: "runtime")

/// Connects the board, the config, and the actions. Call `tick()` about once a second.
@MainActor
public final class DeckRuntime {
    public enum State: String, Sendable {
        case searching, connecting, connected, released
    }

    private static let searchInterval: TimeInterval = 2
    // The board can take 6 s to notice a restarted app, then up to 2 s to say hello.
    private static let helloTimeout: TimeInterval = 8

    public private(set) var state = State.searching {
        didSet {
            if state != oldValue { logger.notice("Board: \(self.state.rawValue, privacy: .public)") }
        }
    }
    public var connectionProblem: String? { boardIsOld ? "The board needs the new firmware." : openProblem }
    /// Why the most recent action failed, or nil if it worked.
    public private(set) var lastFailure: String?
    public var configProblem: String? { store.lastError }

    private let store: ConfigStore
    private let baud: Int?
    private let findPorts: () -> [String]
    private let clock: () -> TimeInterval
    private let dashboard: () -> DashboardState
    private let perform: @Sendable (Command) async throws -> Void

    private var controller: DeckController
    private var port: SerialPort?
    private var openProblem: String?
    private var boardIsOld = false
    // Tells late callbacks from an earlier connection or config apart from current ones.
    private var connection = 0
    private var configVersion = 0
    private var attempts = 0
    private var nextSearch: TimeInterval = 0
    private var helloDeadline: TimeInterval = 0

    /// - Parameter baud: nil leaves the speed alone, for tests on a pretend port.
    public init(
        store: ConfigStore,
        baud: Int? = 460_800,
        findPorts: @escaping () -> [String] = findBoardPorts,
        clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        state: @escaping () -> DashboardState,
        perform: @escaping @Sendable (Command) async throws -> Void
    ) {
        self.store = store
        self.baud = baud
        self.findPorts = findPorts
        self.clock = clock
        dashboard = state
        self.perform = perform
        controller = DeckController(config: store.config)
    }

    public func tick() {
        if let config = store.check() {
            configVersion += 1
            handle(.configChanged(config))
        }
        handle(.state(dashboard()))
        handle(.tick)
        if state == .connecting, clock() >= helloDeadline { disconnect(to: .searching) }
        if state == .searching, clock() >= nextSearch { search() }
    }

    /// Lets another program, such as the firmware uploader, use the port.
    public func release() {
        openProblem = nil
        boardIsOld = false
        disconnect(to: .released)
    }

    public func reconnect() {
        disconnect(to: .searching)
        search()
    }

    /// Call after the Mac wakes, because the old connection may be dead without saying so.
    public func wake() {
        if state != .released { reconnect() }
    }

    private func search() {
        nextSearch = clock() + Self.searchInterval
        openProblem = nil
        let paths = findPorts()
        guard !paths.isEmpty else {
            boardIsOld = false
            return
        }
        let path = paths[attempts % paths.count]
        attempts += 1
        connection += 1
        let current = connection
        do {
            port = try SerialPort(
                path: path, baud: baud,
                onLine: { [weak self] line in
                    guard let message = BoardMessage(line: line) else { return }
                    onMain { self?.received(message, on: current) }
                },
                onClose: { [weak self] in
                    onMain { self?.lost(current) }
                }
            )
            state = .connecting
            helloDeadline = clock() + Self.helloTimeout
        } catch {
            openProblem = (error as? SerialPortError)?.message ?? error.localizedDescription
        }
    }

    private func disconnect(to state: State) {
        port?.close()
        port = nil
        connection += 1
        self.state = state
        handle(.disconnected)
    }

    private func received(_ message: BoardMessage, on connection: Int) {
        guard connection == self.connection else { return }
        if case .hello(let version) = message {
            logger.notice("The board asked for the screen")
            boardIsOld = version != protocolVersion
            if boardIsOld { helloDeadline = clock() + Self.helloTimeout }
            state = boardIsOld ? .connecting : .connected
        }
        handle(.board(message))
    }

    private func lost(_ connection: Int) {
        guard connection == self.connection else { return }
        disconnect(to: .searching)
    }

    private func handle(_ event: DeckEvent) {
        for effect in controller.handle(event, now: clock()) {
            switch effect {
            case .send(let message):
                port?.write(message.encoded())
            case .sendIcon(let rev, let index, let action, let style):
                let pixels = iconPixels(for: action, style)
                port?.write(HostMessage.icon(rev: rev, index: index, size: style.size, pixels: pixels).encoded())
            case .run(let command, let button):
                run(command, button)
            }
        }
    }

    private func run(_ command: Command, _ button: Int?) {
        let version = configVersion
        let label = switch command {
        case .button: button.map { store.config.buttons[$0].label } ?? "Button"
        case .openMeeting: "Meeting"
        case .openClaude: "Claude"
        }
        Task { [perform] in
            var failure: String?
            do {
                try await perform(command)
            } catch {
                failure = (error as? ActionFailure)?.message ?? error.localizedDescription
            }
            lastFailure = failure.map { "\(label): \($0)" }
            if let lastFailure { logger.error("\(lastFailure)") }
            handle(.state(dashboard()))
            if let button, version == configVersion { handle(.finished(button: button, ok: failure == nil)) }
        }
    }
}

/// Runs work on the main thread in the order it was asked for.
private func onMain(_ work: @escaping @MainActor @Sendable () -> Void) {
    DispatchQueue.main.async { MainActor.assumeIsolated(work) }
}
