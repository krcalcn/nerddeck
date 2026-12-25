import Foundation
import Testing
@testable import NerdDeckCore

private let mic = ButtonConfig(label: "Mic", color: "334155", action: .toggleMic)
private let spotify = ButtonConfig(label: "Spotify", color: "15803D", action: .spotify)
private let focus = ButtonConfig(label: "Focus", color: "3C3489", action: .focus)
private let deploy = ButtonConfig(label: "Deploy", color: "993556", action: .script(path: "/deploy.sh"), confirm: true)
private let build = ButtonConfig(label: "Build", color: "2D3748", action: .script(path: "/build.sh"))

private let main = DeckConfig(buttons: [mic, spotify, focus, deploy])
private let other = DeckConfig(buttons: [build])

private func view(_ button: ButtonConfig, _ status: ButtonStatus = .none, label: String? = nil) -> ButtonView {
    ButtonView(label: label ?? button.label, color: fill(button, status), ink: "FFFFFF", border: nil, status: status, holds: button.action == .spotify)
}

private func fill(_ button: ButtonConfig, _ status: ButtonStatus) -> String {
    switch status {
    case .none, .running: button.color!
    case .done: "15803D"
    case .failed: "7F1D1D"
    case .on: "B91C1C"
    case .confirm: "B45309"
    }
}

private func icon(_ index: Int, _ button: ButtonConfig, _ status: ButtonStatus = .none, rev: Int = 1) -> DeckEffect {
    .sendIcon(rev: rev, index: index, button.action, IconStyle(isOn: status == .on, fill: fill(button, status), ink: "FFFFFF", size: 40))
}

private func screen(_ buttons: [ButtonView]) -> ScreenView {
    ScreenView(layout: .today, theme: .midnight, clock: idle.clock, claude: .none, meeting: idle.meeting, song: idle.song, buttons: buttons)
}

private let idle = DashboardState(clock: ClockView(time: "14:32", date: "Sat 26 Dec", muted: false))

private func changed(_ change: (inout DashboardState) -> Void) -> DeckEvent {
    var state = idle
    change(&state)
    return .state(state)
}

private func button(_ index: Int, _ view: ButtonView, rev: Int = 1) -> DeckEffect {
    .send(.part(rev: rev, .button(index, view)))
}

private struct Deck {
    var controller: DeckController
    var n = 0
    var rev = 0

    init(_ config: DeckConfig = main, connected: Bool = true) {
        controller = DeckController(config: config)
        send(.state(idle), at: 0)
        if connected { send(.board(.hello(version: 3)), at: 0) }
    }

    @discardableResult
    mutating func send(_ event: DeckEvent, at now: TimeInterval) -> [DeckEffect] {
        let effects = controller.handle(event, now: now)
        for case .send(.screen(let rev, _)) in effects { self.rev = rev }
        return effects
    }

    /// Presses a place and returns everything except the ack, which it checks.
    @discardableResult
    mutating func press(_ at: Int, hold: Bool = false, at now: TimeInterval) -> [DeckEffect] {
        n += 1
        let effects = send(.board(.press(n: n, at: at, hold: hold, rev: rev)), at: now)
        #expect(effects.first == .send(.ack(n: n)))
        return Array(effects.dropFirst())
    }
}

private func run(_ button: ButtonConfig, _ index: Int, hold: Bool = false) -> DeckEffect {
    .run(.button(button.action, hold: hold), button: index)
}

@Test func helloSendsTheScreenThenItsIconsEveryTime() {
    var deck = Deck(connected: false)
    for rev in 1...2 {
        #expect(deck.send(.board(.hello(version: 3)), at: 0) == [
            .send(.screen(rev: rev, screen([view(mic), view(spotify), view(focus), view(deploy)]))),
            icon(0, mic, rev: rev),
            icon(1, spotify, rev: rev),
            icon(2, focus, rev: rev),
            icon(3, deploy, rev: rev),
        ])
    }
}

@Test func anOldBoardGetsNoScreen() {
    var deck = Deck(connected: false)
    #expect(deck.send(.board(.hello(version: 2)), at: 0) == [])
    #expect(deck.send(.tick, at: 10) == [])
}

@Test func onlyChangedPartsAreSent() {
    var deck = Deck()
    #expect(deck.send(.state(idle), at: 1) == [])
    #expect(deck.send(changed { $0.clock.time = "14:33" }, at: 2)
        == [.send(.part(rev: 1, .clock(ClockView(time: "14:33", date: "Sat 26 Dec", muted: false))))])
    let meeting = MeetingView(title: "Lunch", when: "in 5 min", kind: .soon, canJoin: true)
    let song = SongView(text: "Artist - Song", playing: true)
    #expect(deck.send(changed { $0.clock.time = "14:33"; $0.claude = .done; $0.meeting = meeting; $0.song = song }, at: 3) == [
        .send(.part(rev: 1, .claude(.done))), .send(.part(rev: 1, .meeting(meeting))), .send(.part(rev: 1, .song(song))),
    ])
}

@Test func theMicButtonIsOnWhileMuted() {
    var deck = Deck()
    let muted = changed { $0.clock.muted = true }
    #expect(deck.send(muted, at: 1) == [
        .send(.part(rev: 1, .clock(ClockView(time: "14:32", date: "Sat 26 Dec", muted: true)))),
        button(0, view(mic, .on)),
        icon(0, mic, .on, rev: 1),
    ])
    #expect(deck.send(.board(.hello(version: 3)), at: 2).contains(
        icon(0, mic, .on, rev: 2)))
    #expect(deck.send(.state(idle), at: 3).contains(
        icon(0, mic, rev: 2)))
}

@Test func aTapRunsTheButtonWithoutARunningStatus() {
    var deck = Deck()
    #expect(deck.press(0, at: 1) == [run(mic, 0)])
    #expect(deck.send(.finished(button: 0, ok: true), at: 1) == [])
}

@Test func aHoldIsPassedOn() {
    var deck = Deck()
    #expect(deck.press(1, hold: true, at: 1) == [run(spotify, 1, hold: true)])
}

@Test func theMeetingAndClaudeCornerRunTheirCommands() {
    var deck = Deck()
    #expect(deck.press(4, at: 1) == [.run(.openMeeting, button: nil)])
    #expect(deck.press(5, at: 2) == [.run(.openClaude, button: nil)])
    #expect(deck.press(6, at: 3) == [])
}

@Test func anActionThatFailsShowsFailedForThreeSeconds() {
    var deck = Deck()
    deck.press(1, at: 1)
    #expect(deck.send(.finished(button: 1, ok: false), at: 1) == [button(1, view(spotify, .failed)), icon(1, spotify, .failed)])
    #expect(!deck.send(.tick, at: 3.9).contains(button(1, view(spotify))))
    #expect(deck.send(.tick, at: 4).contains(button(1, view(spotify))))
}

@Test func focusShowsTimeLeftThenDone() {
    var deck = Deck()
    #expect(deck.send(changed { $0.focus = .running(left: 1510) }, at: 1) == [button(2, view(focus, label: "25:10"))])
    #expect(deck.send(changed { $0.focus = .running(left: 9) }, at: 2) == [button(2, view(focus, label: "0:09"))])
    #expect(deck.send(changed { $0.focus = .done }, at: 3) == [button(2, view(focus, .done, label: "Done")), icon(2, focus, .done)])
}

@Test func stoppingTheFocusTimerNeedsASecondTap() {
    var deck = Deck()
    #expect(deck.press(2, at: 1) == [run(focus, 2)])
    deck.send(.finished(button: 2, ok: true), at: 1)
    deck.send(changed { $0.focus = .running(left: 1500) }, at: 1)
    #expect(deck.press(2, at: 2) == [button(2, view(focus, .confirm, label: "25:00")), icon(2, focus, .confirm)])
    #expect(deck.press(2, at: 3).contains(run(focus, 2)))
}

@Test func dismissingAFinishedFocusTimerNeedsOneTap() {
    var deck = Deck()
    deck.send(changed { $0.focus = .done }, at: 1)
    #expect(deck.press(2, at: 2) == [run(focus, 2)])
}

@Test func stalePressesAndMissingButtonsAreAckedButDoNothing() {
    var deck = Deck(other)
    #expect(deck.send(.board(.press(n: 5, at: 0, hold: false, rev: 0)), at: 1) == [.send(.ack(n: 5))])
    #expect(deck.press(1, at: 1) == [])
    #expect(deck.press(99, at: 1) == [])
    #expect(deck.press(-1, at: 1) == [])
}

@Test func aResentPressIsAckedButRunsOnce() {
    var deck = Deck()
    let press = DeckEvent.board(.press(n: 1, at: 4, hold: false, rev: 1))
    #expect(deck.send(press, at: 1).count == 2)
    #expect(deck.send(press, at: 1.25) == [.send(.ack(n: 1))])
}

@Test func aPressAfterTheBoardRestartsIsNotMistakenForAResend() {
    var deck = Deck()
    deck.send(.board(.press(n: 1, at: 0, hold: false, rev: 1)), at: 1)
    deck.send(.finished(button: 0, ok: true), at: 1)
    deck.send(.board(.hello(version: 3)), at: 2)
    #expect(deck.send(.board(.press(n: 1, at: 0, hold: false, rev: 2)), at: 3).count == 2)
}

@Test func aConfirmButtonRunsOnTheSecondPress() {
    var deck = Deck()
    #expect(deck.press(3, at: 1) == [button(3, view(deploy, .confirm)), icon(3, deploy, .confirm)])
    #expect(deck.press(3, at: 3.9) == [run(deploy, 3), button(3, view(deploy, .running)), icon(3, deploy)])
}

@Test func aConfirmButtonResetsAfterThreeSeconds() {
    var deck = Deck()
    deck.press(3, at: 1)
    #expect(deck.send(.tick, at: 1.5) == [])
    #expect(deck.send(.tick, at: 4).contains(button(3, view(deploy))))
    #expect(deck.press(3, at: 5) == [button(3, view(deploy, .confirm)), icon(3, deploy, .confirm)])
}

@Test func aLateSecondPressDoesNotConfirmEvenBeforeATick() {
    var deck = Deck()
    deck.press(3, at: 1)
    #expect(!deck.press(3, at: 4.5).contains(run(deploy, 3)))
    #expect(deck.press(3, at: 5).contains(run(deploy, 3)))
}

@Test func aResentPressDoesNotConfirm() {
    var deck = Deck()
    let press = DeckEvent.board(.press(n: 1, at: 3, hold: false, rev: 1))
    deck.send(press, at: 1)
    #expect(deck.send(press, at: 1.25) == [.send(.ack(n: 1))])
}

@Test(arguments: [0, 4])
func pressingSomethingElseCancelsTheConfirm(place: Int) {
    var deck = Deck()
    deck.press(3, at: 1)
    #expect(deck.press(place, at: 1.5).contains(button(3, view(deploy))))
    #expect(deck.press(3, at: 2) == [button(3, view(deploy, .confirm)), icon(3, deploy, .confirm)])
}

@Test(arguments: [(true, ButtonStatus.done), (false, .failed)])
func aScriptShowsRunningThenItsResultForThreeSeconds(ok: Bool, status: ButtonStatus) {
    var deck = Deck(other)
    #expect(deck.press(0, at: 1) == [run(build, 0), button(0, view(build, .running))])
    #expect(deck.press(0, at: 2) == [])
    #expect(deck.send(.finished(button: 0, ok: ok), at: 10) == [button(0, view(build, status)), icon(0, build, status)])
    #expect(!deck.send(.tick, at: 12.9).contains(button(0, view(build))))
    #expect(deck.send(.tick, at: 13).contains(button(0, view(build))))
}

@Test func disconnectingClearsThePendingConfirm() {
    var deck = Deck()
    deck.press(3, at: 1)
    #expect(deck.send(.disconnected, at: 1.5) == [])
    deck.send(.board(.hello(version: 3)), at: 2)
    #expect(deck.press(3, at: 2.5) == [button(3, view(deploy, .confirm), rev: 2), icon(3, deploy, .confirm, rev: 2)])
}

@Test func aScriptFinishingWhileDisconnectedShowsItsResultOnReconnect() {
    func buttons(_ effects: [DeckEffect]) -> [ButtonView]? {
        if case .send(.screen(_, let screen)) = effects.first { screen.buttons } else { nil }
    }
    var deck = Deck(other)
    deck.press(0, at: 1)
    deck.send(.disconnected, at: 2)
    #expect(deck.send(.finished(button: 0, ok: false), at: 3) == [])
    #expect(buttons(deck.send(.board(.hello(version: 3)), at: 4)) == [view(build, .failed)])
    #expect(buttons(deck.send(.board(.hello(version: 3)), at: 7)) == [view(build)])
}

@Test func changingTheConfigStartsFresh() {
    var deck = Deck()
    deck.press(0, at: 1)
    #expect(deck.send(.configChanged(other), at: 2) == [
        .send(.screen(rev: 2, screen([view(build)]))),
        icon(0, build, rev: 2),
    ])
    #expect(deck.send(.finished(button: 0, ok: true), at: 3) == [])
}

@Test func nothingIsSentWhileDisconnected() {
    var deck = Deck(connected: false)
    #expect(deck.send(.tick, at: 100) == [])
    #expect(deck.send(changed { $0.clock.muted = true }, at: 100) == [])
    #expect(deck.send(.configChanged(other), at: 100) == [])
}

@Test func pingsEveryTwoSecondsWithTheMessageCount() {
    var deck = Deck()
    #expect(deck.send(.tick, at: 1.9) == [])
    #expect(deck.send(.tick, at: 2) == [.send(.ping(rev: 1, count: 5))])
    #expect(deck.send(.tick, at: 3) == [])
    deck.send(changed { $0.clock.muted = true }, at: 3)
    #expect(deck.send(.tick, at: 4) == [.send(.ping(rev: 1, count: 8))])
    deck.send(.configChanged(other), at: 5)
    #expect(deck.send(.tick, at: 7) == [.send(.ping(rev: 2, count: 2))])
}

@Test func buttonsWithoutAColorTakeTheThemes() {
    let plain = ButtonConfig(label: "Mic", action: .toggleMic)
    var deck = Deck(DeckConfig(buttons: [plain, mic], layout: .bigClock, theme: .paper))
    let effects = deck.send(.board(.hello(version: 3)), at: 1)
    guard case .send(.screen(_, let sent)) = effects.first else { Issue.record("no screen"); return }
    let paper = Theme.paper.buttons[0]
    #expect(sent.layout == .bigClock && sent.theme == .paper)
    #expect(sent.buttons[0] == ButtonView(label: "Mic", color: paper.fill, ink: paper.ink, border: paper.border, status: .none, holds: false))
    #expect(sent.buttons[1].color == "334155" && sent.buttons[1].ink == "FFFFFF")
    #expect(effects[1] == .sendIcon(rev: 2, index: 0, .toggleMic, IconStyle(isOn: false, fill: paper.fill, ink: paper.icon, size: 28)))
    let muted = deck.send(changed { $0.clock.muted = true }, at: 2)
    #expect(muted.contains(button(0, ButtonView(label: "Mic", color: "B91C1C", ink: "FFFFFF", border: nil, status: .on, holds: false), rev: 2)))
}
