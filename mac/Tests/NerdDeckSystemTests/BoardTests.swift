import NerdDeckCore
import Foundation
import Synchronization
import Testing
@testable import NerdDeckSystem

/// Needs the board attached. Run with: NERDDECK_BOARD=1 swift test --filter Board
@Suite(.enabled(if: ProcessInfo.processInfo.environment["NERDDECK_BOARD"] == "1"), .serialized)
struct BoardTests {
    @Test func theBoardIsFound() {
        #expect(findBoardPorts().count == 1)
    }

    /// Pretend ports do not enforce this, so it needs a real one.
    @Test func onlyOneOwnerAtATime() async throws {
        let path = try #require(findBoardPorts().first)
        let open = { try SerialPort(path: path, baud: 460800, onLine: { _ in }, onClose: {}) }
        let port = try open()
        #expect(throws: SerialPortError.self) { try open() }

        // Closing finishes in the background, and the next test needs the port.
        port.close()
        var reopened: SerialPort?
        for _ in 1...100 where reopened == nil {
            reopened = try? open()
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(reopened != nil, "the port must be free again after closing")
        reopened?.close()
        try await Task.sleep(for: .milliseconds(200))
    }

    @Test func theBoardTakesAScreenAndStaysInSync() async throws {
        let path = try #require(findBoardPorts().first)
        let messages = Mutex<[BoardMessage]>([])
        let received = AsyncStream<BoardMessage>.makeStream()
        let port = try SerialPort(
            path: path, baud: 460800,
            onLine: { if let message = BoardMessage(line: $0) { received.continuation.yield(message) } },
            onClose: { received.continuation.finish() }
        )
        defer { port.close() }

        let buttons = (1...4).map { ButtonConfig(label: "Test \($0)", color: "1D4ED8", action: .toggleMic) }
        var controller = DeckController(config: DeckConfig(buttons: buttons))
        let icon = Data(repeating: 0xFF, count: 3200)
        func perform(_ event: DeckEvent) {
            for effect in controller.handle(event, now: ProcessInfo.processInfo.systemUptime) {
                switch effect {
                case .send(let message): port.write(message.encoded())
                case .sendIcon(let rev, let index, _, _): port.write(HostMessage.icon(rev: rev, index: index, size: 40, pixels: icon).encoded())
                case .run: break
                }
            }
        }

        let collector = Task {
            for await message in received.stream { messages.withLock { $0.append(message) } }
        }
        defer { collector.cancel() }

        var handled = 0
        var firstHello: TimeInterval?
        let start = ProcessInfo.processInfo.systemUptime
        while ProcessInfo.processInfo.systemUptime - start < 18 {
            let all = messages.withLock { $0 }
            for message in all[handled...] {
                if firstHello == nil { firstHello = ProcessInfo.processInfo.systemUptime - start }
                perform(.board(message))
            }
            handled = all.count
            perform(.tick)
            try await Task.sleep(for: .milliseconds(20))
        }
        let hellos = messages.withLock { $0.filter { $0 == .hello(version: 3) }.count }
        #expect(try #require(firstHello) < 9)
        #expect(hellos == 1, "more than one hello means the board had to ask for the screen again")
    }
}
