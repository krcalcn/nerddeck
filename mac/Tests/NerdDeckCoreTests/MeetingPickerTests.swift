import Foundation
import Testing
@testable import NerdDeckCore

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return calendar
}()

private func at(_ day: Int, _ hour: Int, _ minute: Int, month: Int = 12) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
}

private let now = at(9, 14, 32)
private let link = URL(string: "https://zoom.us/j/1")!

/// Minutes are counted from `now`.
private func event(_ title: String = "Review", from start: Double, to end: Double, others: Bool = true, link: URL? = nil) -> MeetingEvent {
    MeetingEvent(title: title, start: now + start * 60, end: now + end * 60, hasOthers: others, link: link)
}

private func view(_ events: MeetingEvent..., at time: Date = now) -> MeetingView {
    nextMeeting(.allowed(events), now: time, calendar: calendar).view
}

@Test(arguments: [
    (61, "at 15:33", MeetingView.Kind.normal),
    (60, "in 60 min", .normal),
    (6, "in 6 min", .normal),
    (5, "in 5 min", .soon),
    (1.0 / 3, "in 1 min", .soon),
    (0, "30 min left", .now),
    (-4, "26 min left", .now),
    (-5, "25 min left", .normal),
])
func aMeetingCountsDown(start: Double, when: String, kind: MeetingView.Kind) {
    #expect(view(event(from: start, to: start + 30)) == MeetingView(title: "Review", when: when, kind: kind, canJoin: false))
}

@Test func theNextMeetingTakesOverFiveMinutesBefore() {
    let current = event("Now", from: -20, to: 30)
    #expect(view(current, event("Next", from: 6, to: 30)).title == "Now")
    #expect(view(current, event("Next", from: 5, to: 30)).title == "Next")
}

@Test func backToBackMeetingsSwitchOnTime() {
    #expect(view(event("First", from: -30, to: 0), event("Second", from: 0, to: 30)).title == "Second")
}

@Test func ofTwoOverlappingTheLaterStartIsShown() {
    let long = event("Long", from: -60, to: 60), late = event("Late", from: -10, to: 20)
    #expect(view(long, late).title == "Late")
    #expect(view(late, long).title == "Late")
}

@Test func ofTwoAtTheSameTimeTheOneWithALinkIsShown() {
    let plain = event("Plain", from: 10, to: 20), call = event("Call", from: 10, to: 20, link: link)
    #expect(view(plain, call).title == "Call")
    #expect(view(call, plain).title == "Call")
}

@Test func aMeetingThatEndsNowIsOver() {
    #expect(view(event(from: -30, to: 0)).title == "No meetings")
}

@Test func aMeetingCanCrossMidnight() {
    let late = MeetingEvent(title: "Late", start: at(9, 23, 30), end: at(10, 0, 30), hasOthers: true, link: nil)
    #expect(view(late, at: at(10, 0, 10)) == MeetingView(title: "Late", when: "20 min left", kind: .normal, canJoin: false))
    let early = MeetingEvent(title: "Early", start: at(10, 0, 20), end: at(10, 0, 50), hasOthers: true, link: nil)
    #expect(view(early, at: at(9, 23, 50)).when == "in 30 min")
}

@Test func tomorrowIsShownWhenTodayIsDone() {
    func morning(_ day: Int) -> MeetingEvent {
        MeetingEvent(title: "Standup", start: at(day, 9, 30), end: at(day, 10, 0), hasOthers: true, link: nil)
    }
    #expect(view(morning(10)) == MeetingView(title: "Standup", when: "Tomorrow 09:30", kind: .dim, canJoin: false))
    #expect(view(morning(11)) == MeetingView(title: "No meetings", when: "", kind: .dim, canJoin: false))
}

@Test func tomorrowIsRightWhenTheClocksChange() {
    let standup = MeetingEvent(title: "Standup", start: at(25, 9, 30, month: 10), end: at(25, 10, 0, month: 10), hasOthers: true, link: nil)
    #expect(view(standup, at: at(24, 20, 0, month: 10)).when == "Tomorrow 09:30")
}

@Test func blocksWithNobodyElseAreSkipped() {
    #expect(view(event("Focus", from: -60, to: 300, others: false), event(from: 12, to: 40)).when == "in 12 min")
    #expect(view(event("Call", from: 12, to: 40, others: false, link: link)).title == "Call")
}

@Test func aTapJoinsOrOpensTheCalendar() {
    let withLink = nextMeeting(.allowed([event(from: 5, to: 30, link: link)]), now: now, calendar: calendar)
    #expect(withLink.view.canJoin && withLink.target == .join(link))
    let without = nextMeeting(.allowed([event(from: 5, to: 30)]), now: now, calendar: calendar)
    #expect(!without.view.canJoin && without.target == .openCalendar)
    #expect(nextMeeting(.allowed([]), now: now, calendar: calendar).target == .openCalendar)
}

@Test func missingAccessIsExplained() {
    let denied = nextMeeting(.denied, now: now, calendar: calendar)
    #expect(denied.view == MeetingView(title: "Allow Calendar access") && denied.target == .openPrivacySettings)
    let none = nextMeeting(.noAccount, now: now, calendar: calendar)
    #expect(none.view == MeetingView(title: "Add your calendar") && none.target == .openAccounts)
}

@Test func aMeetingWithoutATitleStillShows() {
    #expect(view(event("  ", from: 5, to: 30)).title == "Meeting")
}
