import Darwin
import Foundation
import Testing

/// A pretend serial cable. The test holds one end and SerialPort opens the other.
final class Cable: Sendable {
    let end: Int32
    let path: String

    init() throws {
        var end: Int32 = 0
        var other: Int32 = 0
        var name = [CChar](repeating: 0, count: 128)
        try #require(openpty(&end, &other, &name, nil, nil) == 0)
        var options = termios()
        tcgetattr(other, &options)
        cfmakeraw(&options)
        tcsetattr(other, TCSANOW, &options)
        Darwin.close(other)
        self.end = end
        path = String(decoding: name.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
    }

    func send(_ text: String) {
        let bytes = Array(text.utf8)
        #expect(Darwin.write(end, bytes, bytes.count) == bytes.count)
    }

    func receive(_ count: Int) -> Data {
        var data = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while data.count < count {
            var ready = pollfd(fd: end, events: Int16(POLLIN), revents: 0)
            guard poll(&ready, 1, 2000) > 0 else { break }
            let got = Darwin.read(end, &chunk, chunk.count)
            guard got > 0 else { break }
            data.append(contentsOf: chunk[..<got])
        }
        return data
    }

    /// Whatever has arrived so far, without waiting.
    func available() -> Data {
        var data = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        var ready = pollfd(fd: end, events: Int16(POLLIN), revents: 0)
        while poll(&ready, 1, 0) > 0 {
            let got = Darwin.read(end, &chunk, chunk.count)
            guard got > 0 else { break }
            data.append(contentsOf: chunk[..<got])
        }
        return data
    }

    func unplug() {
        Darwin.close(end)
    }
}

func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<200 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}
