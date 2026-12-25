import Foundation

public struct ClockView: Equatable, Sendable {
    public var time: String
    public var date: String
    public var muted: Bool

    public init(time: String, date: String, muted: Bool) {
        self.time = time
        self.date = date
        self.muted = muted
    }
}

public enum ClaudeKind: String, Sendable {
    case none, needs, done, working
}

public struct MeetingView: Equatable, Sendable {
    public enum Kind: String, Sendable {
        case normal, soon, now, dim
    }

    public var title: String
    public var when: String
    public var kind: Kind
    public var canJoin: Bool

    public init(title: String = "", when: String = "", kind: Kind = .dim, canJoin: Bool = false) {
        self.title = title
        self.when = when
        self.kind = kind
        self.canJoin = canJoin
    }
}

public struct SongView: Equatable, Sendable {
    public var text: String
    public var playing: Bool

    public init(text: String = "", playing: Bool = false) {
        self.text = text
        self.playing = playing
    }
}

public enum ButtonStatus: String, Sendable {
    case none, running, done, failed, on, confirm
}

public struct ButtonView: Equatable, Sendable {
    public var label: String
    /// Colors as "RRGGBB", already chosen for the status.
    public var color: String
    public var ink: String
    public var border: String?
    public var status: ButtonStatus
    /// Whether holding the button does something different from tapping it.
    public var holds: Bool

    public init(label: String, color: String, ink: String, border: String?, status: ButtonStatus, holds: Bool) {
        self.label = label
        self.color = color
        self.ink = ink
        self.border = border
        self.status = status
        self.holds = holds
    }
}

public enum FocusState: Equatable, Sendable {
    case idle
    /// Seconds left.
    case running(left: Int)
    case done
}

/// What the Mac currently knows, before buttons and their results are added.
public struct DashboardState: Equatable, Sendable {
    public var clock: ClockView
    public var claude: ClaudeKind
    public var meeting: MeetingView
    public var song: SongView
    public var focus: FocusState

    public init(
        clock: ClockView, claude: ClaudeKind = .none, meeting: MeetingView = MeetingView(),
        song: SongView = SongView(), focus: FocusState = .idle
    ) {
        self.clock = clock
        self.claude = claude
        self.meeting = meeting
        self.song = song
        self.focus = focus
    }
}

/// Everything the board draws.
public struct ScreenView: Equatable, Sendable {
    public var layout: Layout
    public var theme: Theme
    public var clock: ClockView
    public var claude: ClaudeKind
    public var meeting: MeetingView
    public var song: SongView
    public var buttons: [ButtonView]

    public init(
        layout: Layout, theme: Theme,
        clock: ClockView, claude: ClaudeKind, meeting: MeetingView, song: SongView, buttons: [ButtonView]
    ) {
        self.layout = layout
        self.theme = theme
        self.clock = clock
        self.claude = claude
        self.meeting = meeting
        self.song = song
        self.buttons = buttons
    }
}

public enum PartView: Equatable, Sendable {
    case clock(ClockView)
    case claude(ClaudeKind)
    case meeting(MeetingView)
    case song(SongView)
    case button(Int, ButtonView)
}

public func clockView(now: Date, calendar: Calendar, muted: Bool) -> ClockView {
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = calendar.timeZone
    let parts = gregorian.dateComponents([.weekday, .day, .month, .hour, .minute], from: now)
    let days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    func twoDigits(_ number: Int) -> String { number < 10 ? "0\(number)" : "\(number)" }
    return ClockView(
        time: "\(twoDigits(parts.hour!)):\(twoDigits(parts.minute!))",
        date: "\(days[parts.weekday! - 1]) \(parts.day!) \(months[parts.month! - 1])",
        muted: muted
    )
}

/// Text the board's fonts can draw. Accented Latin letters stay, and other alphabets become Latin.
public func screenText(_ text: String, limit: Int = 80) -> String {
    let latin = (text.applyingTransform(.toLatin, reverse: false) ?? text).precomposedStringWithCanonicalMapping
    var drawable = ""
    for scalar in latin.unicodeScalars {
        if scalar.properties.isWhitespace {
            drawable.append(" ")
        } else if (0x21...0x7E).contains(scalar.value) || (0xA1...0x17F).contains(scalar.value) && scalar.value != 0xAD {
            drawable.unicodeScalars.append(scalar)
        } else {
            let plain = String(scalar).applyingTransform(StringTransform("Latin-ASCII"), reverse: false) ?? ""
            drawable.unicodeScalars.append(contentsOf: plain.unicodeScalars.filter { (0x20...0x7E).contains($0.value) })
        }
    }
    let tidy = drawable.split(separator: " ").joined(separator: " ")
    return String(tidy.prefix(limit)).trimmingCharacters(in: .whitespaces)
}
