import Foundation
import zlib

/// The board and the Mac must agree on this.
public let protocolVersion = 3

public enum BoardMessage: Equatable, Sendable {
    case hello(version: Int)
    /// `at` is a button from 0, or a place from `DeckController`.
    case press(n: Int, at: Int, hold: Bool, rev: Int)

    /// Returns nil for noise, damaged lines, and unknown messages.
    public init?(line: Data) {
        let line = Data(line)
        guard let tab = line.lastIndex(of: UInt8(ascii: "\t")),
              sealed(line[..<tab]) == line,
              let raw = try? JSONDecoder().decode(RawBoardMessage.self, from: line[..<tab])
        else { return nil }
        switch raw.t {
        case "hello":
            guard let version = raw.v else { return nil }
            self = .hello(version: version)
        case "press":
            guard let n = raw.n, let at = raw.at, let hold = raw.hold, let rev = raw.rev else { return nil }
            self = .press(n: n, at: at, hold: hold, rev: rev)
        default:
            return nil
        }
    }
}

private struct RawBoardMessage: Decodable {
    var t: String
    var v: Int?
    var n: Int?
    var at: Int?
    var hold: Bool?
    var rev: Int?
}

public enum HostMessage: Equatable, Sendable {
    case screen(rev: Int, ScreenView)
    case part(rev: Int, PartView)
    case icon(rev: Int, index: Int, size: Int, pixels: Data)
    case ping(rev: Int, count: Int)
    case ack(n: Int)

    /// The complete line to send, with its checksum and newline.
    public func encoded() -> Data {
        var raw = RawHostMessage()
        switch self {
        case .screen(let rev, let screen):
            raw.t = "screen"
            raw.rev = rev
            raw.boxes = boxes(of: screen.layout)
            raw.theme = RawTheme(screen.theme)
            raw.clock = RawClock(screen.clock)
            raw.claude = RawClaude(k: screen.claude.rawValue)
            raw.meet = RawMeeting(screen.meeting)
            raw.song = RawSong(screen.song)
            raw.buttons = screen.buttons.map(RawButtonView.init)
        case .part(let rev, let part):
            raw.t = "part"
            raw.rev = rev
            switch part {
            case .clock(let clock): (raw.p, raw.v) = ("clock", RawClock(clock))
            case .claude(let kind): (raw.p, raw.v) = ("claude", RawClaude(k: kind.rawValue))
            case .meeting(let meeting): (raw.p, raw.v) = ("meet", RawMeeting(meeting))
            case .song(let song): (raw.p, raw.v) = ("song", RawSong(song))
            case .button(let index, let button): (raw.p, raw.i, raw.v) = ("button", index, RawButtonView(button))
            }
        case .icon(let rev, let index, let size, let pixels):
            raw.t = "icon"
            raw.rev = rev
            raw.i = index
            raw.s = size
            raw.px = pixels.base64EncodedString()
        case .ping(let rev, let count):
            raw.t = "ping"
            raw.rev = rev
            raw.count = count
        case .ack(let n):
            raw.t = "ack"
            raw.n = n
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let json = try? encoder.encode(raw) else {
            preconditionFailure("A message made of strings, numbers and booleans always encodes")
        }
        return sealed(json) + Data("\n".utf8)
    }
}

/// The order is the board's: buttons, meeting, Claude, clock, song. All zeros means left out.
private func boxes(of layout: Layout) -> [[Int]] {
    (layout.buttons + [layout.meeting, layout.claude, layout.clock, layout.song ?? Box(0, 0, 0, 0)])
        .map { [$0.x, $0.y, $0.width, $0.height] }
}

private struct RawTheme: Encodable {
    var bg, top, x, soft, dim, line, link, soon, now, play, pause: String

    init(_ theme: Theme) {
        (bg, top, x) = (theme.background, theme.top, theme.text)
        (soft, dim, line, link) = (theme.soft, theme.dim, theme.line, theme.link)
        (soon, now, play, pause) = (theme.soon, theme.now, theme.playing, theme.paused)
    }
}

private struct RawClock: Encodable {
    var x, d: String
    var m: Bool

    init(_ clock: ClockView) {
        (x, d, m) = (screenText(clock.time), screenText(clock.date), clock.muted)
    }
}

private struct RawClaude: Encodable {
    var k: String
}

private struct RawMeeting: Encodable {
    var x, w, k: String
    var j: Bool

    init(_ meeting: MeetingView) {
        (x, w, k, j) = (screenText(meeting.title), screenText(meeting.when), meeting.kind.rawValue, meeting.canJoin)
    }
}

private struct RawSong: Encodable {
    var x: String
    var on: Bool

    init(_ song: SongView) {
        (x, on) = (screenText(song.text), song.playing)
    }
}

private struct RawButtonView: Encodable {
    var l, c, k, b, s: String
    var h: Bool

    init(_ button: ButtonView) {
        (l, c, k, b) = (screenText(button.label), button.color, button.ink, button.border ?? button.color)
        (s, h) = (button.status.rawValue, button.holds)
    }
}

private struct RawHostMessage: Encodable {
    var t = ""
    var rev: Int?
    var i: Int?
    var s: Int?
    var n: Int?
    var count: Int?
    var px: String?
    var boxes: [[Int]]?
    var theme: RawTheme?
    var clock: RawClock?
    var claude: RawClaude?
    var meet: RawMeeting?
    var song: RawSong?
    var buttons: [RawButtonView]?
    var p: String?
    var v: (any Encodable)?

    enum CodingKeys: CodingKey {
        case t, rev, i, s, n, count, px, boxes, theme, clock, claude, meet, song, buttons, p, v
    }

    func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(t, forKey: .t)
        try fields.encodeIfPresent(rev, forKey: .rev)
        try fields.encodeIfPresent(i, forKey: .i)
        try fields.encodeIfPresent(s, forKey: .s)
        try fields.encodeIfPresent(n, forKey: .n)
        try fields.encodeIfPresent(count, forKey: .count)
        try fields.encodeIfPresent(px, forKey: .px)
        try fields.encodeIfPresent(boxes, forKey: .boxes)
        try fields.encodeIfPresent(theme, forKey: .theme)
        try fields.encodeIfPresent(clock, forKey: .clock)
        try fields.encodeIfPresent(claude, forKey: .claude)
        try fields.encodeIfPresent(meet, forKey: .meet)
        try fields.encodeIfPresent(song, forKey: .song)
        try fields.encodeIfPresent(buttons, forKey: .buttons)
        try fields.encodeIfPresent(p, forKey: .p)
        if let v { try fields.encode(v, forKey: .v) }
    }
}

/// The JSON, a tab, and its CRC-32 as eight lowercase hex digits.
func sealed(_ json: Data) -> Data {
    let crc = json.withUnsafeBytes { bytes in
        crc32(0, bytes.bindMemory(to: UInt8.self).baseAddress, UInt32(bytes.count))
    }
    let hex = String(crc, radix: 16)
    return json + Data(("\t" + String(repeating: "0", count: 8 - hex.count) + hex).utf8)
}
