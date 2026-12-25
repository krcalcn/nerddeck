import Foundation

/// Turns chunks of serial data into whole lines.
public struct LineSplitter {
    private static let longest = 8192
    private var pending = Data()
    private var skipping = false

    public init() {}

    public mutating func add(_ data: Data) -> [Data] {
        var lines: [Data] = []
        var rest = data[...]
        while let newline = rest.firstIndex(of: UInt8(ascii: "\n")) {
            pending.append(rest[..<newline])
            if pending.last == UInt8(ascii: "\r") { pending.removeLast() }
            if !skipping && pending.count <= Self.longest { lines.append(pending) }
            pending = Data()
            skipping = false
            rest = rest[(newline + 1)...]
        }
        pending.append(rest)
        if pending.count > Self.longest {
            pending = Data()
            skipping = true
        }
        return lines
    }
}
