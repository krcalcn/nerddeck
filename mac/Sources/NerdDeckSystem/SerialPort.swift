import Darwin
import NerdDeckCore
import Foundation

public struct SerialPortError: Error, Equatable {
    public let message: String
}

/// One open serial connection. Both handlers run on the port's own queue.
public final class SerialPort: @unchecked Sendable {
    private let queue = DispatchQueue(label: "io.github.krcalcn.nerddeck.serial")
    private let descriptor: Int32
    private let onLine: @Sendable (Data) -> Void
    private let onClose: @Sendable () -> Void
    private let reader: any DispatchSourceRead
    private let writer: any DispatchSourceWrite

    // Used only on `queue`.
    private var splitter = LineSplitter()
    private var outbox = Data()
    private var writerIsActive = false
    private var isClosed = false

    /// - Parameters:
    ///   - baud: nil leaves the speed alone, for tests on a pretend port.
    ///   - onClose: called once if the connection is lost, but not after `close()`.
    public init(
        path: String,
        baud: Int?,
        onLine: @escaping @Sendable (Data) -> Void,
        onClose: @escaping @Sendable () -> Void
    ) throws {
        descriptor = try openPort(path: path, baud: baud)
        self.onLine = onLine
        self.onClose = onClose
        reader = DispatchSource.makeReadSource(fileDescriptor: descriptor, queue: queue)
        writer = DispatchSource.makeWriteSource(fileDescriptor: descriptor, queue: queue)

        let sources = DispatchGroup()
        for source in [reader, writer] as [any DispatchSourceProtocol] {
            sources.enter()
            source.setCancelHandler { sources.leave() }
        }
        sources.notify(queue: queue) { [descriptor] in
            _ = Darwin.close(descriptor)
        }
        reader.setEventHandler { [weak self] in self?.readAvailable() }
        writer.setEventHandler { [weak self] in self?.writeWaiting() }
        reader.activate()
    }

    deinit {
        if !isClosed { cancelSources() }
    }

    public func write(_ data: Data) {
        queue.async { [self] in
            guard !isClosed else { return }
            outbox.append(data)
            writeWaiting()
        }
    }

    public func close() {
        queue.async { [self] in shut(report: false) }
    }

    private func readAvailable() {
        var chunk = [UInt8](repeating: 0, count: 4096)
        let count = Darwin.read(descriptor, &chunk, chunk.count)
        if count > 0 {
            splitter.add(Data(chunk[..<count])).forEach(onLine)
        } else if count == 0 || !isTemporary(errno) {
            shut(report: true)
        }
    }

    private func writeWaiting() {
        while !isClosed, !outbox.isEmpty {
            let count = outbox.withUnsafeBytes { Darwin.write(descriptor, $0.baseAddress, $0.count) }
            if count > 0 {
                outbox = Data(outbox.dropFirst(count))
            } else if isTemporary(errno) {
                setWriter(active: true)
                return
            } else {
                shut(report: true)
            }
        }
        setWriter(active: false)
    }

    private func setWriter(active: Bool) {
        guard !isClosed, active != writerIsActive else { return }
        writerIsActive = active
        if active { writer.resume() } else { writer.suspend() }
    }

    private func shut(report: Bool) {
        guard !isClosed else { return }
        cancelSources()
        isClosed = true
        outbox = Data()
        if report { onClose() }
    }

    private func cancelSources() {
        reader.cancel()
        writer.cancel()
        // A suspended source never finishes cancelling.
        if !writerIsActive { writer.resume() }
    }
}

private func isTemporary(_ code: Int32) -> Bool {
    code == EAGAIN || code == EINTR
}

// Values from <sys/ttycom.h> and <IOKit/serial/ioss.h>, whose macros Swift cannot import.
private let takeExclusiveAccess: UInt = 0x2000_740D
private let clearModemLines: UInt = 0x8004_746B
private let setAnySpeed: UInt = 0x8008_5402

private func openPort(path: String, baud: Int?) throws -> Int32 {
    let descriptor = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
    func require(_ worked: Bool, _ step: String) throws {
        guard !worked else { return }
        let reason = String(cString: strerror(errno))
        if descriptor >= 0 { Darwin.close(descriptor) }
        throw SerialPortError(message: "Could not \(step) \(path): \(reason).")
    }
    try require(descriptor >= 0, "open")
    try require(ioctl(descriptor, takeExclusiveAccess) == 0, "get exclusive use of")

    var options = termios()
    try require(tcgetattr(descriptor, &options) == 0, "read the settings of")
    cfmakeraw(&options)
    options.c_cflag |= tcflag_t(CS8 | CREAD | CLOCAL)
    try require(tcsetattr(descriptor, TCSANOW, &options) == 0, "configure")

    if let baud {
        var speed = speed_t(baud)
        try require(ioctl(descriptor, setAnySpeed, &speed) == 0, "set the speed of")
        // These lines are wired to the board's reset circuit.
        var lines = TIOCM_DTR | TIOCM_RTS
        try require(ioctl(descriptor, clearModemLines, &lines) == 0, "release the reset line of")
    }
    return descriptor
}
