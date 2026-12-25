import Foundation
import Testing
@testable import NerdDeckCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func session(_ id: String, _ state: ClaudeKind, minutesAgo: Double = 1) -> ClaudeSession {
    ClaudeSession(id: id, state: state, at: now - minutesAgo * 60, app: "com.example.\(id)")
}

@Test func theNewestLineWins() {
    let lines = "1800000002.5 needs com.example.term\n1800000001 working com.example.term\n"
    #expect(claudeSession(id: "a", lines: lines)
        == ClaudeSession(id: "a", state: .needs, at: Date(timeIntervalSince1970: 1_800_000_002.5), app: "com.example.term"))
}

@Test func ofTwoAtTheSameTimeTheLaterLineWins() {
    #expect(claudeSession(id: "a", lines: "5 working -\n5 done -\n")?.state == .done)
}

@Test func damagedLinesAreSkipped() {
    let lines = "garbage\n9 dancing -\nnan needs -\ninf needs -\n7 working\n6 done - extra\n5 working -\n99"
    #expect(claudeSession(id: "a", lines: lines) == ClaudeSession(id: "a", state: .working, at: Date(timeIntervalSince1970: 5), app: nil))
    #expect(claudeSession(id: "a", lines: "") == nil)
}

@Test func idleIsNothing() {
    let idle = claudeSession(id: "a", lines: "5 working -\n6 idle -\n")
    #expect(idle?.state == ClaudeKind.none)
    #expect(mostUrgent([session("a", .none)], now: now) == nil)
    #expect(mostUrgent([], now: now) == nil)
}

@Test func theMostUrgentSessionIsShown() {
    let needs = session("n", .needs, minutesAgo: 30), done = session("d", .done, minutesAgo: 20), working = session("w", .working)
    #expect(mostUrgent([working, done, needs], now: now) == needs)
    #expect(mostUrgent([done, working], now: now) == done)
    #expect(mostUrgent([working], now: now) == working)
}

@Test func theNewestOfEqualsIsShown() {
    let older = session("a", .done, minutesAgo: 9), newer = session("b", .done, minutesAgo: 3)
    #expect(mostUrgent([older, newer], now: now) == newer)
    #expect(mostUrgent([newer, older], now: now) == newer)
}

@Test func oldNewsIsForgotten() {
    #expect(mostUrgent([session("a", .working, minutesAgo: 119)], now: now) != nil)
    #expect(mostUrgent([session("a", .working, minutesAgo: 121)], now: now) == nil)
    for state in [ClaudeKind.needs, .done] {
        #expect(mostUrgent([session("a", state, minutesAgo: 719)], now: now) != nil)
        #expect(mostUrgent([session("a", state, minutesAgo: 721)], now: now) == nil)
    }
}
