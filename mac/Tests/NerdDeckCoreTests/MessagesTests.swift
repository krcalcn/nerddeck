import Foundation
import Testing
@testable import NerdDeckCore

private func fields(_ message: HostMessage) throws -> NSDictionary {
    let line = message.encoded()
    #expect(line.last == UInt8(ascii: "\n"))
    let parts = line.dropLast().split(separator: UInt8(ascii: "\t"))
    #expect(parts.count == 2)
    #expect(Data(parts[0]) + Data("\t".utf8) + Data(parts[1]) == sealed(Data(parts[0])))
    return try #require(try JSONSerialization.jsonObject(with: Data(parts[0])) as? NSDictionary)
}

private let screen = ScreenView(
    layout: .meetingFirst, theme: .midnight,
    clock: ClockView(time: "14:32", date: "Sat 26 Dec", muted: false),
    claude: .needs,
    meeting: MeetingView(title: "Design review", when: "in 12 min", kind: .normal, canJoin: true),
    song: SongView(text: "Artist - Song", playing: true),
    buttons: [ButtonView(label: "Spotify", color: "15803D", ink: "FFFFFF", border: "123456", status: .none, holds: true)]
)
private var boxFields: NSArray {
    [[0, 180, 80, 60], [80, 180, 80, 60], [160, 180, 80, 60], [240, 180, 80, 60],
     [0, 0, 320, 120], [160, 120, 160, 60], [0, 120, 160, 60], [0, 0, 0, 0]]
}
private var themeFields: NSDictionary {
    ["bg": "000000", "top": "161616", "x": "FFFFFF", "soft": "D1D1D1", "dim": "878787", "line": "2C2C2C",
     "link": "85B7EB", "soon": "FAC775", "now": "F09595", "play": "97C459", "pause": "B3B3B3"]
}
private var clockFields: NSDictionary { ["x": "14:32", "d": "Sat 26 Dec", "m": false] }
private var meetFields: NSDictionary { ["x": "Design review", "w": "in 12 min", "k": "normal", "j": true] }
private var songFields: NSDictionary { ["x": "Artist - Song", "on": true] }
private var buttonFields: NSDictionary { ["l": "Spotify", "c": "15803D", "k": "FFFFFF", "b": "123456", "s": "none", "h": true] }

@Test func sealsWithTheSameChecksumAsTheBoard() {
    #expect(sealed(Data(#"{"t":"ack","n":3}"#.utf8)) == Data("{\"t\":\"ack\",\"n\":3}\tb2c4657c".utf8))
}

@Test func encodesEveryMessage() throws {
    #expect(try fields(.ack(n: 3)) == ["t": "ack", "n": 3])
    #expect(try fields(.ping(rev: 7, count: 9)) == ["t": "ping", "rev": 7, "count": 9])
    #expect(try fields(.screen(rev: 7, screen)) == [
        "t": "screen", "rev": 7, "boxes": boxFields, "theme": themeFields, "clock": clockFields, "claude": ["k": "needs"],
        "meet": meetFields, "song": songFields, "buttons": [buttonFields],
    ])
    #expect(try fields(.part(rev: 7, .clock(screen.clock))) == ["t": "part", "rev": 7, "p": "clock", "v": clockFields])
    #expect(try fields(.part(rev: 7, .claude(.done))) == ["t": "part", "rev": 7, "p": "claude", "v": ["k": "done"]])
    #expect(try fields(.part(rev: 7, .meeting(screen.meeting))) == ["t": "part", "rev": 7, "p": "meet", "v": meetFields])
    #expect(try fields(.part(rev: 7, .song(screen.song))) == ["t": "part", "rev": 7, "p": "song", "v": songFields])
    #expect(try fields(.part(rev: 7, .button(2, screen.buttons[0])))
        == ["t": "part", "rev": 7, "p": "button", "i": 2, "v": buttonFields])
    #expect(try fields(.icon(rev: 7, index: 2, size: 28, pixels: Data([1, 2, 3]))) == ["t": "icon", "rev": 7, "i": 2, "s": 28, "px": "AQID"])
}

@Test func aButtonWithoutABorderSaysSo() throws {
    var plain = screen.buttons[0]
    plain.border = nil
    let sent = try fields(.part(rev: 7, .button(0, plain)))
    #expect((sent["v"] as? NSDictionary)?["b"] as? String == plain.color)
}

@Test func anIconFitsTheLongestLineTheBoardAccepts() {
    #expect(HostMessage.icon(rev: 1_000_000, index: 5, size: 40, pixels: Data(repeating: 0xFF, count: 3200)).encoded().count < 6144)
}

@Test func everyTextIsMadeReadableWhenSent() throws {
    var odd = screen
    odd.meeting.title = "Планы 🎉"
    odd.song.text = "Şarkı\nadı"
    odd.buttons[0].label = "日本"
    let sent = try fields(.screen(rev: 1, odd))
    #expect((sent["meet"] as? NSDictionary)?["x"] as? String == "Plany")
    #expect((sent["song"] as? NSDictionary)?["x"] as? String == "Şarkı adı")
    let label = try #require(((sent["buttons"] as? [NSDictionary])?.first)?["l"] as? String)
    #expect(!label.isEmpty && label.unicodeScalars.allSatisfy { $0.value < 0x180 })
}

@Test(arguments: [
    ("Görüşme şğı İzmir", "Görüşme şğı İzmir"),
    ("Łódź, Café, Ærø, Straße", "Łódź, Café, Ærø, Straße"),
    ("Cafe\u{301}", "Café"),
    ("Demo 🎉", "Demo"),
    ("🚀 Go", "Go"),
    ("Sam’s “plan” – v2…", "Sam's \"plan\" - v2..."),
    ("a\t\n b", "a b"),
    ("", ""),
])
func keepsAccentsAndDropsWhatTheBoardCannotDraw(text: String, expected: String) {
    #expect(screenText(text) == expected)
}

@Test func otherAlphabetsBecomeLatin() {
    let text = screenText("Встреча")
    #expect(text.hasPrefix("Vstre") && text.unicodeScalars.allSatisfy { $0.value < 0x180 })
}

@Test func longTextIsLimited() {
    #expect(screenText(String(repeating: "ş", count: 200)).count == 80)
}

@Test func aFullScreenOfLongTextFitsOneLine() {
    let long = String(repeating: "ş", count: 500)
    var big = screen
    big.meeting = MeetingView(title: long, when: long, kind: .normal, canJoin: true)
    big.song.text = long
    big.buttons = Array(repeating: ButtonView(label: long, color: "000000", ink: "FFFFFF", border: "123456", status: .confirm, holds: true), count: 4)
    #expect(HostMessage.screen(rev: 1_000_000, big).encoded().count < 6144)
}

@Test func theClockUses24HoursAndEnglishNames() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Istanbul"))
    let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 9, minute: 7)))
    #expect(clockView(now: date, calendar: calendar, muted: true) == ClockView(time: "09:07", date: "Sat 5 Dec", muted: true))
    #expect(clockView(now: date + 5 * 3600, calendar: calendar, muted: false).time == "14:07")
}

@Test func decodesBoardMessages() {
    #expect(BoardMessage(line: sealed(Data(#"{"t":"hello","v":3,"w":320,"h":240}"#.utf8))) == .hello(version: 3))
    #expect(BoardMessage(line: sealed(Data(#"{"t":"press","n":3,"at":4,"hold":true,"rev":7}"#.utf8))) == .press(n: 3, at: 4, hold: true, rev: 7))
}

@Test func ignoresNoiseAndDamage() {
    let good = sealed(Data(#"{"t":"press","n":3,"at":4,"hold":true,"rev":7}"#.utf8))
    for index in good.indices {
        var bad = good
        bad[index] ^= 1
        #expect(BoardMessage(line: bad) == nil)
    }
    #expect(BoardMessage(line: Data("ets Jul 29 2019 12:21:46".utf8)) == nil)
    #expect(BoardMessage(line: Data(#"{"t":"hello","v":1}"#.utf8)) == nil)
    #expect(BoardMessage(line: sealed(Data(#"{"t":"press","n":3}"#.utf8))) == nil)
    #expect(BoardMessage(line: Data()) == nil)
}

@Test func splitsLinesAcrossReads() {
    var splitter = LineSplitter()
    #expect(splitter.add(Data("one\ntw".utf8)) == [Data("one".utf8)])
    #expect(splitter.add(Data("o\r\nthree\n".utf8)) == [Data("two".utf8), Data("three".utf8)])
}

@Test func dropsALineThatNeverEnds() {
    var splitter = LineSplitter()
    #expect(splitter.add(Data(repeating: 65, count: 8193)).isEmpty)
    #expect(splitter.add(Data("tail\nnext\n".utf8)) == [Data("next".utf8)])
}
