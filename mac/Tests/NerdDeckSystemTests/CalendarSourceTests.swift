import NerdDeckCore
import Foundation
import Testing
@testable import NerdDeckSystem

private let me = CalendarEntry.Person(isMe: true)
private let other = CalendarEntry.Person()

private func entry(_ people: [CalendarEntry.Person], allDay: Bool = false, cancelled: Bool = false, texts: [String] = []) -> CalendarEntry {
    CalendarEntry(
        title: "Review", start: Date(timeIntervalSince1970: 0), end: Date(timeIntervalSince1970: 60),
        isAllDay: allDay, isCancelled: cancelled, people: people, texts: texts
    )
}

@Test func allDayCancelledAndDeclinedEventsAreSkipped() {
    #expect(entry([me, other]).meeting != nil)
    #expect(entry([me, other], allDay: true).meeting == nil)
    #expect(entry([me, other], cancelled: true).meeting == nil)
    #expect(entry([.init(isMe: true, declined: true), other]).meeting == nil)
    #expect(entry([me, .init(declined: true)]).meeting != nil)
}

@Test func roomsAndTheUserAreNotOthers() {
    #expect(entry([me, other]).meeting?.hasOthers == true)
    #expect(entry([me, .init(isRoom: true)]).meeting?.hasOthers == false)
    #expect(entry([]).meeting?.hasOthers == false)
}

@Test func theLinkComesFromTheEventsTexts() {
    #expect(entry([], texts: ["", "https://zoom.us/j/1"]).meeting?.link?.absoluteString == "https://zoom.us/j/1")
}

@Test func onlyTheNamedCalendarsCount() {
    let titles = ["Work", "Home", "Work"]
    #expect(chooseCalendars(titles, wanted: []) == .init(indices: [0, 1, 2], problem: nil))
    #expect(chooseCalendars(titles, wanted: ["Work"]) == .init(indices: [0, 2], problem: nil))
    #expect(chooseCalendars(titles, wanted: ["Home", "Gone"]) == .init(indices: [1], problem: #"There is no calendar named "Gone"."#))
}

@Test func aWrongNameDoesNotHideEveryMeeting() {
    #expect(chooseCalendars(["Work"], wanted: ["Wrk"]) == .init(indices: [0], problem: #"There is no calendar named "Wrk"."#))
}
