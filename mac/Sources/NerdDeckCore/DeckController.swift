import Foundation

public enum Command: Equatable, Sendable {
    case button(Action, hold: Bool)
    case openMeeting
    case openClaude
}

public enum DeckEvent: Sendable {
    case disconnected
    case board(BoardMessage)
    case configChanged(DeckConfig)
    /// Must follow every `.run` effect that has a button, whether or not the action worked.
    case finished(button: Int, ok: Bool)
    case state(DashboardState)
    case tick
}

public struct IconStyle: Equatable, Sendable {
    /// Draws the button's other picture, such as the crossed-out mic.
    public var isOn: Bool
    /// The color behind the icon, which its soft edges are mixed with.
    public var fill: String
    public var ink: String
    public var size: Int

    public init(isOn: Bool, fill: String, ink: String, size: Int) {
        self.isOn = isOn
        self.fill = fill
        self.ink = ink
        self.size = size
    }
}

/// Must be carried out strictly in order, because pings count the messages before them.
public enum DeckEffect: Equatable, Sendable {
    case send(HostMessage)
    case sendIcon(rev: Int, index: Int, Action, IconStyle)
    case run(Command, button: Int?)
}

/// Decides what the board shows and does. It has no I/O and no clock of its own.
public struct DeckController: Sendable {
    private static let confirmWindow: TimeInterval = 3
    private static let resultDuration: TimeInterval = 3
    private static let pingInterval: TimeInterval = 2
    private static let meetingPlace = 4
    private static let claudePlace = 5

    private struct Result {
        var ok: Bool
        var until: TimeInterval
    }

    private struct PressID: Equatable {
        var rev: Int
        var n: Int
    }

    private var config: DeckConfig
    private var state = DashboardState(clock: ClockView(time: "", date: "", muted: false))
    private var connected = false

    private var rev = 0
    private var sentCount = 0
    private var sentScreen: ScreenView?
    private var sentIcons: [IconStyle] = []
    private var lastPing: TimeInterval = 0
    private var lastPress: PressID?

    private var awaitingConfirm: (button: Int, until: TimeInterval)?
    private var running: Set<Int> = []
    private var results: [Int: Result] = [:]

    public init(config: DeckConfig) {
        self.config = config
    }

    public mutating func handle(_ event: DeckEvent, now: TimeInterval) -> [DeckEffect] {
        switch event {
        case .disconnected:
            connected = false
            awaitingConfirm = nil
            return []
        case .board(.hello(let version)):
            connected = version == protocolVersion
            return sendScreen(now: now)
        case .board(.press(let n, let place, let hold, let rev)):
            return [.send(.ack(n: n))] + press(place, hold: hold, id: PressID(rev: rev, n: n), now: now)
        case .configChanged(let config):
            self.config = config
            awaitingConfirm = nil
            running = []
            results = [:]
            return sendScreen(now: now)
        case .finished(let button, let ok):
            guard running.remove(button) != nil else { return [] }
            results[button] = Result(ok: ok, until: now + Self.resultDuration)
            return refresh(now: now)
        case .state(let state):
            self.state = state
            return refresh(now: now)
        case .tick:
            return refresh(now: now) + ping(now: now)
        }
    }

    private mutating func press(_ place: Int, hold: Bool, id: PressID, now: TimeInterval) -> [DeckEffect] {
        guard connected, id.rev == rev, id != lastPress else { return [] }
        lastPress = id
        if place == Self.meetingPlace || place == Self.claudePlace {
            awaitingConfirm = nil
            return [.run(place == Self.meetingPlace ? .openMeeting : .openClaude, button: nil)] + refresh(now: now)
        }
        guard config.buttons.indices.contains(place), !running.contains(place) else { return [] }
        let button = config.buttons[place]

        let confirmed = awaitingConfirm.map { $0.button == place && now < $0.until } ?? false
        awaitingConfirm = nil
        if needsConfirm(button) && !confirmed {
            awaitingConfirm = (place, now + Self.confirmWindow)
            return refresh(now: now)
        }
        running.insert(place)
        results[place] = nil
        return [.run(.button(button.action, hold: hold), button: place)] + refresh(now: now)
    }

    private func needsConfirm(_ button: ButtonConfig) -> Bool {
        if button.action == .focus, case .running = state.focus { return true }
        return button.confirm
    }

    private mutating func sendScreen(now: TimeInterval) -> [DeckEffect] {
        guard connected else { return [] }
        rev += 1
        let screen = screen(now: now)
        sentScreen = screen
        sentIcons = icons(now: now)
        sentCount = 1 + sentIcons.count
        lastPing = now
        return [.send(.screen(rev: rev, screen))] + sentIcons.indices.map(sendIcon)
    }

    /// Sends the parts that look different from what the board was last sent.
    private mutating func refresh(now: TimeInterval) -> [DeckEffect] {
        if let pending = awaitingConfirm, now >= pending.until { awaitingConfirm = nil }
        results = results.filter { now < $0.value.until }
        guard connected, let old = sentScreen else { return [] }
        let new = screen(now: now)
        var parts: [PartView] = []
        if new.clock != old.clock { parts.append(.clock(new.clock)) }
        if new.claude != old.claude { parts.append(.claude(new.claude)) }
        if new.meeting != old.meeting { parts.append(.meeting(new.meeting)) }
        if new.song != old.song { parts.append(.song(new.song)) }
        for index in new.buttons.indices where new.buttons[index] != old.buttons[index] {
            parts.append(.button(index, new.buttons[index]))
        }
        let oldIcons = sentIcons
        sentIcons = icons(now: now)
        let newIcons = sentIcons.indices.filter { sentIcons[$0] != oldIcons[$0] }
        sentScreen = new
        sentCount += parts.count + newIcons.count
        return parts.map { .send(.part(rev: rev, $0)) } + newIcons.map(sendIcon)
    }

    private mutating func ping(now: TimeInterval) -> [DeckEffect] {
        guard connected, now - lastPing >= Self.pingInterval else { return [] }
        lastPing = now
        return [.send(.ping(rev: rev, count: sentCount))]
    }

    private func sendIcon(_ index: Int) -> DeckEffect {
        .sendIcon(rev: rev, index: index, config.buttons[index].action, sentIcons[index])
    }

    private func icons(now: TimeInterval) -> [IconStyle] {
        config.buttons.enumerated().map { index, button in
            let colors = colors(of: button, at: index, now: now)
            return IconStyle(
                isOn: button.action == .toggleMic && state.clock.muted,
                fill: colors.fill, ink: colors.icon, size: config.layout.iconSize(ofButton: index)
            )
        }
    }

    private func colors(of button: ButtonConfig, at index: Int, now: TimeInterval) -> ButtonColors {
        config.theme.colors(ofButton: index, custom: button.color, status: status(of: button, at: index, now: now))
    }

    private func screen(now: TimeInterval) -> ScreenView {
        ScreenView(
            layout: config.layout, theme: config.theme,
            clock: state.clock, claude: state.claude, meeting: state.meeting, song: state.song,
            buttons: config.buttons.enumerated().map { index, button in
                let colors = colors(of: button, at: index, now: now)
                return ButtonView(
                    label: label(of: button), color: colors.fill, ink: colors.ink, border: colors.border,
                    status: status(of: button, at: index, now: now), holds: button.action == .spotify
                )
            }
        )
    }

    private func label(of button: ButtonConfig) -> String {
        guard button.action == .focus else { return button.label }
        switch state.focus {
        case .idle: return button.label
        case .running(let left): return "\(left / 60):\(left % 60 < 10 ? "0" : "")\(left % 60)"
        case .done: return "Done"
        }
    }

    private func status(of button: ButtonConfig, at index: Int, now: TimeInterval) -> ButtonStatus {
        if awaitingConfirm?.button == index, needsConfirm(button) { return .confirm }
        var isScript = false
        if case .script = button.action { isScript = true }
        if isScript && running.contains(index) { return .running }
        if let result = results[index], now < result.until {
            if !result.ok { return .failed }
            if isScript { return .done }
        }
        if button.action == .toggleMic && state.clock.muted { return .on }
        if button.action == .focus && state.focus == .done { return .done }
        return .none
    }
}
