import Foundation
import Synchronization
import Testing
@testable import NerdDeckSystem

private final class Recorder: Sendable {
    private let state = Mutex<(lines: [String], closes: Int)>(([], 0))

    var lines: [String] { state.withLock { $0.lines } }
    var closes: Int { state.withLock { $0.closes } }

    func line(_ data: Data) { state.withLock { $0.lines.append(String(decoding: data, as: UTF8.self)) } }
    func close() { state.withLock { $0.closes += 1 } }

    func open(_ cable: Cable) throws -> SerialPort {
        try SerialPort(path: cable.path, baud: nil, onLine: line, onClose: close)
    }
}

@Test func linesArriveWhole() async throws {
    let cable = try Cable(), recorder = Recorder()
    let port = try recorder.open(cable)
    defer { port.close() }
    cable.send("one\ntw")
    cable.send("o\n")
    #expect(await eventually { recorder.lines == ["one", "two"] })
}

@Test func aLargeWriteArrivesCompleteAndInOrder() throws {
    let cable = try Cable(), recorder = Recorder()
    let port = try recorder.open(cable)
    defer { port.close() }
    let first = Data((0..<30_000).map { UInt8($0 % 251) })
    port.write(first)
    port.write(Data("end".utf8))
    #expect(cable.receive(first.count + 3) == first + Data("end".utf8))
}

@Test func linesStillArriveWhileAWriteIsStuck() async throws {
    let cable = try Cable(), recorder = Recorder()
    let port = try recorder.open(cable)
    defer { port.close() }
    port.write(Data(repeating: 1, count: 200_000))
    cable.send("tap\n")
    #expect(await eventually { recorder.lines == ["tap"] })
}

@Test func unpluggingReportsCloseOnce() async throws {
    let cable = try Cable(), recorder = Recorder()
    let port = try recorder.open(cable)
    cable.unplug()
    #expect(await eventually { recorder.closes == 1 })
    port.write(Data("late".utf8))
    port.close()
    try await Task.sleep(for: .milliseconds(100))
    #expect(recorder.closes == 1)
}

@Test func closingItOurselvesIsNotReported() async throws {
    let cable = try Cable(), recorder = Recorder()
    let port = try recorder.open(cable)
    port.write(Data(repeating: 1, count: 200_000))
    port.close()
    port.close()
    try await Task.sleep(for: .milliseconds(100))
    #expect(recorder.closes == 0)
}

@Test func openingAMissingPortFails() {
    #expect(throws: SerialPortError.self) {
        try SerialPort(path: "/dev/cu.not-a-real-port", baud: nil, onLine: { _ in }, onClose: {})
    }
}
