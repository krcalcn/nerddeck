import Foundation

public struct Box: Equatable, Sendable {
    public var x, y, width, height: Int

    public init(_ x: Int, _ y: Int, _ width: Int, _ height: Int) {
        (self.x, self.y, self.width, self.height) = (x, y, width, height)
    }
}

/// Where each part goes on the 320x240 screen. The boxes fill it completely.
public struct Layout: Equatable, Sendable {
    public var name: String
    public var buttons: [Box]
    public var meeting, claude: Box
    /// Never left out, because it carries the mute warning.
    public var clock: Box
    public var song: Box?

    /// Low buttons need a smaller icon to leave room for the label.
    public func iconSize(ofButton index: Int) -> Int {
        buttons[index].height < 80 ? 28 : 40
    }

    private static func row(y: Int, height: Int) -> [Box] {
        (0..<mostButtons).map { Box($0 * 80, y, 80, height) }
    }

    public static let today = Layout(
        name: "Today", buttons: row(y: 148, height: 92),
        meeting: Box(0, 50, 320, 70), claude: Box(210, 0, 110, 50), clock: Box(0, 0, 210, 50), song: Box(0, 120, 320, 28)
    )
    public static let sideRail = Layout(
        name: "Side rail", buttons: (0..<mostButtons).map { Box(240, $0 * 60, 80, 60) },
        meeting: Box(0, 60, 240, 120), claude: Box(160, 0, 80, 60), clock: Box(0, 0, 160, 60), song: Box(0, 180, 240, 60)
    )
    public static let bigClock = Layout(
        name: "Big clock", buttons: row(y: 180, height: 60),
        meeting: Box(0, 90, 320, 60), claude: Box(240, 0, 80, 90), clock: Box(0, 0, 240, 90), song: Box(0, 150, 320, 30)
    )
    public static let meetingFirst = Layout(
        name: "Meeting first", buttons: row(y: 180, height: 60),
        meeting: Box(0, 0, 320, 120), claude: Box(160, 120, 160, 60), clock: Box(0, 120, 160, 60), song: nil
    )
    public static let bigButtons = Layout(
        name: "Big buttons", buttons: [Box(0, 60, 160, 90), Box(160, 60, 160, 90), Box(0, 150, 160, 90), Box(160, 150, 160, 90)],
        meeting: Box(80, 0, 160, 60), claude: Box(240, 0, 80, 60), clock: Box(0, 0, 80, 60), song: nil
    )
    public static let split = Layout(
        name: "Split", buttons: [Box(160, 0, 80, 120), Box(240, 0, 80, 120), Box(160, 120, 80, 120), Box(240, 120, 80, 120)],
        meeting: Box(0, 60, 160, 90), claude: Box(0, 180, 160, 60), clock: Box(0, 0, 160, 60), song: Box(0, 150, 160, 30)
    )

    public static let all = [today, sideRail, bigClock, meetingFirst, bigButtons, split]
}

/// Colors as "RRGGBB".
public struct ButtonColors: Equatable, Sendable {
    public var fill, ink, icon: String
    public var border: String?

    public init(fill: String, ink: String = "FFFFFF", icon: String = "FFFFFF", border: String? = nil) {
        (self.fill, self.ink, self.icon, self.border) = (fill, ink, icon, border)
    }
}

/// Colors as "RRGGBB". Red for muted and the Claude colors are the board's own, the same in every theme.
public struct Theme: Equatable, Sendable {
    public var name: String
    public var background, top, text, soft, dim, line: String
    public var link, soon, now, playing, paused: String
    public var buttons: [ButtonColors]

    /// What a button looks like in its current state. Its own color, if it has one, replaces the theme's.
    public func colors(ofButton index: Int, custom: String?, status: ButtonStatus) -> ButtonColors {
        switch status {
        case .done: return ButtonColors(fill: "15803D")
        case .failed: return ButtonColors(fill: "7F1D1D")
        case .on: return ButtonColors(fill: "B91C1C")
        case .confirm: return ButtonColors(fill: "B45309")
        case .none, .running:
            guard let custom else { return buttons[index] }
            let ink = isLight(custom) ? "111111" : "FFFFFF"
            return ButtonColors(fill: custom, ink: ink, icon: ink)
        }
    }

    public static let midnight = Theme(
        name: "Midnight", background: "000000", top: "161616", text: "FFFFFF", soft: "D1D1D1", dim: "878787", line: "2C2C2C",
        link: "85B7EB", soon: "FAC775", now: "F09595", playing: "97C459", paused: "B3B3B3",
        buttons: ["334155", "15803D", "3C3489", "993556"].map { ButtonColors(fill: $0) }
    )
    public static let paper = Theme(
        name: "Paper", background: "F4F1EA", top: "E6E0D3", text: "211F1A", soft: "5B574C", dim: "6E695C", line: "CFC8B8",
        link: "185FA5", soon: "954F00", now: "B42318", playing: "27700A", paused: "6E695C",
        buttons: ["334155", "15803D", "534AB7", "B0315F"].map {
            ButtonColors(fill: "FFFFFF", ink: "211F1A", icon: $0, border: "CFC8B8")
        }
    )
    public static let amber = Theme(
        name: "Amber", background: "0B0700", top: "0B0700", text: "FFB638", soft: "D08F20", dim: "B07B1C", line: "5C400E",
        link: "FFD98A", soon: "FFE7B0", now: "FFFFFF", playing: "D08F20", paused: "B07B1C",
        buttons: Array(repeating: ButtonColors(fill: "0B0700", ink: "FFB638", icon: "FFB638", border: "8A6016"), count: mostButtons)
    )
    public static let mono = Theme(
        name: "Mono", background: "000000", top: "000000", text: "FFFFFF", soft: "B3B3B3", dim: "878787", line: "333333",
        link: "B3B3B3", soon: "FAC775", now: "F09595", playing: "FFFFFF", paused: "878787",
        buttons: Array(repeating: ButtonColors(fill: "1F1F1F"), count: mostButtons)
    )
    public static let ocean = Theme(
        name: "Ocean", background: "071A2B", top: "0C2A43", text: "EAF6FF", soft: "A9CDE6", dim: "7FA3BC", line: "1C4563",
        link: "7FD1E8", soon: "FFCF7A", now: "FFA3A3", playing: "6FE0B8", paused: "A9CDE6",
        buttons: ["12507A", "0F6E56", "2F5FA8", "5A4FA3"].map { ButtonColors(fill: $0) }
    )

    public static let all = [midnight, paper, amber, mono, ocean]
}

/// Whether white text on this color would be hard to read.
private func isLight(_ color: String) -> Bool {
    let value = Int(color, radix: 16) ?? 0
    let parts = [value >> 16 & 0xFF, value >> 8 & 0xFF, value & 0xFF].map { pow(Double($0) / 255, 2.2) }
    // Above this, the contrast with white is less than 3 to 1.
    return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2] > 0.3
}
