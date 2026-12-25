import Foundation
import Synchronization
import Testing
@testable import NerdDeckCore
@testable import NerdDeckSystem

private func configJSON(first: String = "Go") -> Data {
    Data(#"""
    {"buttons":[
      {"label":"\#(first)","action":{"type":"script","path":"/go"}},
      {"label":"Bad","action":{"type":"script","path":"/bad"}},
      {"label":"Slow","action":{"type":"script","path":"/slow"}},
      {"label":"Mic","action":{"type":"toggle-mic"}}
    ]}
    """#.utf8)
}

private func script(_ path: String) -> Command {
    .button(.script(path: path), hold: false)
}

/// Pretend actions. "/bad" fails, and "/slow" waits until the test lets it finish.
private final class Actions: Sendable {
    private let state = Mutex<(ran: [Command], waiting: [CheckedContinuation<Void, Never>])>(([], []))

    var ran: [Command] { state.withLock { $0.ran } }
    var waiting: Int { state.withLock { $0.waiting.count } }

    func perform(_ command: Command) async throws {
        state.withLock { $0.ran.append(command) }
        if command == script("/bad") { throw ActionFailure(message: "It broke.") }
        if command == .openMeeting { throw ActionFailure(message: "No link.") }
        if command == script("/slow") {
            await withCheckedContinuation { done in state.withLock { $0.waiting.append(done) } }
        }
    }

    func finishOldest() {
        state.withLock { $0.waiting.removeFirst() }.resume()
    }
}

/// The runtime with a pretend cable, pretend actions, and a clock the test moves.
@MainActor
private final class Bench {
    var ports: [String] = []
    var now: TimeInterval = 100
    var state = DashboardState(clock: ClockView(time: "14:32", date: "Sat 26 Dec", muted: false))
    let actions = Actions()
    let store: ConfigStore
    private(set) var runtime: DeckRuntime!
    private var received = Data()

    init() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "nerddeck-run-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try configJSON().write(to: folder.appending(path: "config.json"))
        store = ConfigStore(folder: folder)
        runtime = DeckRuntime(
            store: store, baud: nil,
            findPorts: { [unowned self] in ports },
            clock: { [unowned self] in now },
            state: { [unowned self] in state },
            perform: actions.perform
        )
    }

    func tick(after seconds: TimeInterval = 0) {
        now += seconds
        runtime.tick()
    }

    func connect() async throws -> Cable {
        let cable = try Cable()
        ports = [cable.path]
        tick(after: 2)
        hello(cable)
        #expect(await until { self.runtime.state == .connected })
        return cable
    }

    func hello(_ cable: Cable, version: Int = 3) {
        send(#"{"t":"hello","v":\#(version),"w":320,"h":240}"#, to: cable)
    }

    func press(_ place: Int, n: Int, rev: Int = 1, on cable: Cable) {
        send(#"{"t":"press","n":\#(n),"at":\#(place),"hold":false,"rev":\#(rev)}"#, to: cable)
    }

    private func send(_ json: String, to cable: Cable) {
        cable.send(String(decoding: sealed(Data(json.utf8)), as: UTF8.self) + "\n")
    }

    /// Everything the pretend board has received, as text.
    func sent(to cable: Cable) -> String {
        received.append(cable.available())
        return String(decoding: received, as: UTF8.self)
    }

    func until(_ condition: @MainActor () -> Bool) async -> Bool {
        for _ in 0..<200 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }
}

@MainActor
@Test func helloIsAnsweredWithTheScreenAndItsIcons() async throws {
    let bench = try Bench()
    #expect(bench.runtime.state == .searching)
    let cable = try await bench.connect()
    #expect(await bench.until { bench.sent(to: cable).components(separatedBy: "\n").count == 6 })
    let kinds = bench.sent(to: cable).split(separator: "\n").map { line in
        ["screen", "icon"].first { line.contains(#""t":"\#($0)""#) } ?? "other"
    }
    #expect(kinds == ["screen", "icon", "icon", "icon", "icon"])
}

@MainActor
@Test func aPressRunsItsActionAndShowsTheResult() async throws {
    let bench = try Bench()
    let cable = try await bench.connect()
    bench.press(0, n: 1, on: cable)
    #expect(await bench.until { bench.sent(to: cable).contains(#""s":"done""#) })
    #expect(bench.actions.ran == [script("/go")])
    #expect(bench.runtime.lastFailure == nil)
}

@MainActor
@Test func aFailedActionIsShownOnTheButtonAndExplained() async throws {
    let bench = try Bench()
    let cable = try await bench.connect()
    bench.press(1, n: 1, on: cable)
    #expect(await bench.until { bench.sent(to: cable).contains(#""s":"failed""#) })
    #expect(bench.runtime.lastFailure == "Bad: It broke.")
    bench.tick(after: 4)
    bench.press(0, n: 2, on: cable)
    #expect(await bench.until { bench.runtime.lastFailure == nil })
}

@MainActor
@Test func unpluggingAndRepluggingRecovers() async throws {
    let bench = try Bench()
    let first = try await bench.connect()
    bench.ports = []
    first.unplug()
    #expect(await bench.until { bench.runtime.state == .searching })
    bench.tick(after: 2)
    #expect(bench.runtime.state == .searching)
    _ = try await bench.connect()
}

@MainActor
@Test func aSilentPortIsGivenUpAndTheNextOneTried() async throws {
    let bench = try Bench()
    let silent = try Cable(), board = try Cable()
    bench.ports = [silent.path, board.path]
    bench.tick()
    #expect(bench.runtime.state == .connecting)
    bench.tick(after: 7.9)
    #expect(bench.runtime.state == .connecting)
    bench.tick(after: 0.2)
    bench.hello(board)
    #expect(await bench.until { bench.runtime.state == .connected })
}

@MainActor
@Test func releasingFreesThePortUntilAskedToReconnect() async throws {
    let bench = try Bench()
    _ = try await bench.connect()
    bench.runtime.release()
    #expect(bench.runtime.state == .released)
    bench.tick(after: 10)
    #expect(bench.runtime.state == .released)
    bench.runtime.reconnect()
    #expect(bench.runtime.state == .connecting)
}

@MainActor
@Test func wakingFromSleepReconnectsButLeavesAReleasedBoardAlone() async throws {
    let bench = try Bench()
    let cable = try await bench.connect()
    bench.runtime.wake()
    #expect(bench.runtime.state == .connecting)
    bench.hello(cable)
    #expect(await bench.until { bench.runtime.state == .connected })
    bench.runtime.release()
    bench.runtime.wake()
    #expect(bench.runtime.state == .released)
}

@MainActor
@Test func aPortThatCannotBeOpenedIsExplained() throws {
    let bench = try Bench()
    bench.ports = ["/dev/cu.not-a-real-port"]
    bench.tick()
    #expect(bench.runtime.state == .searching)
    #expect(bench.runtime.connectionProblem == "Could not open /dev/cu.not-a-real-port: No such file or directory.")
    bench.ports = []
    bench.tick(after: 2)
    #expect(bench.runtime.connectionProblem == nil)
}

@MainActor
@Test func editingTheConfigSendsTheNewButtons() async throws {
    let bench = try Bench()
    let cable = try await bench.connect()
    try configJSON(first: "Edited").write(to: bench.store.file, options: .atomic)
    bench.tick(after: 1)
    #expect(await bench.until { bench.sent(to: cable).contains("Edited") })
}

@MainActor
@Test func aScriptFromBeforeAnEditDoesNotFinishTheNewOne() async throws {
    let bench = try Bench()
    let cable = try await bench.connect()
    bench.press(2, n: 1, on: cable)
    #expect(await bench.until { bench.actions.waiting == 1 })
    try configJSON(first: "Edited").write(to: bench.store.file, options: .atomic)
    bench.tick(after: 1)
    bench.press(2, n: 2, rev: 2, on: cable)
    #expect(await bench.until { bench.actions.waiting == 2 })

    bench.actions.finishOldest()
    try await Task.sleep(for: .milliseconds(100))
    #expect(!bench.sent(to: cable).contains(#""s":"done""#))
    bench.actions.finishOldest()
    #expect(await bench.until { bench.sent(to: cable).contains(#""s":"done""#) })
}

@MainActor
@Test func aPressShowsTheNewStateWithoutWaitingForATick() async throws {
    let bench = try Bench()
    let cable = try await bench.connect()
    bench.state.clock.muted = true
    bench.press(3, n: 1, on: cable)
    #expect(await bench.until { bench.sent(to: cable).contains(#""s":"on""#) })
}

@MainActor
@Test func aProblemWithTheMeetingIsExplained() async throws {
    let bench = try Bench()
    let cable = try await bench.connect()
    bench.press(4, n: 1, on: cable)
    #expect(await bench.until { bench.runtime.lastFailure == "Meeting: No link." })
}

@MainActor
@Test func anOldBoardIsExplained() async throws {
    let bench = try Bench()
    let cable = try Cable()
    bench.ports = [cable.path]
    bench.tick(after: 2)
    bench.hello(cable, version: 1)
    #expect(await bench.until { bench.runtime.connectionProblem == "The board needs the new firmware." })
    bench.tick(after: 20)
    #expect(bench.runtime.connectionProblem == "The board needs the new firmware.")
    #expect(bench.sent(to: cable).isEmpty)
}
