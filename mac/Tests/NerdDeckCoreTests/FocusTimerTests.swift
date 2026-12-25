import Foundation
import Testing
@testable import NerdDeckCore

private let start = Date(timeIntervalSince1970: 1_800_000_000)

private func running() -> FocusTimer {
    var timer = FocusTimer()
    timer.tap(now: start, minutes: 25)
    return timer
}

@Test func aTapStartsTheTimerAndAnotherStopsIt() {
    var timer = FocusTimer()
    #expect(timer.state(now: start) == .idle)
    timer.tap(now: start, minutes: 25)
    #expect(timer.state(now: start) == .running(left: 1500))
    timer.tap(now: start + 60, minutes: 25)
    #expect(timer.state(now: start + 60) == .idle)
}

@Test func secondsLeftRoundUp() {
    #expect(running().state(now: start + 0.4) == .running(left: 1500))
    #expect(running().state(now: start + 1499.9) == .running(left: 1))
}

@Test func theTimerFinishesOnceAndATapClearsIt() {
    var timer = running()
    let early = timer.finishIfDue(now: start + 1499)
    let onTime = timer.finishIfDue(now: start + 1500)
    let again = timer.finishIfDue(now: start + 1501)
    #expect(!early && onTime && !again)
    #expect(timer.state(now: start + 9000) == .done)
    timer.tap(now: start + 9000, minutes: 25)
    #expect(timer.state(now: start + 9000) == .idle)
    let afterClearing = timer.finishIfDue(now: start + 9001)
    #expect(!afterClearing)
}

@Test func aSavedTimerKeepsItsEnd() throws {
    var loaded = try JSONDecoder().decode(FocusTimer.self, from: JSONEncoder().encode(running()))
    #expect(loaded.state(now: start + 100) == .running(left: 1400))
    let ended = loaded.finishIfDue(now: start + 5000)
    #expect(ended && loaded.state(now: start + 5000) == .done)
}
