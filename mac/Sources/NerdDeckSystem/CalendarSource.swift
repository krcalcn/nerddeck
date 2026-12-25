import NerdDeckCore
import EventKit
import os

private let logger = Logger(subsystem: "io.github.krcalcn.nerddeck", category: "calendar")

/// Reads today's and tomorrow's events from the Mac's Calendar app. Never logs what an event says.
@MainActor
public final class CalendarSource: NSObject {
    private static let readInterval: TimeInterval = 60

    public private(set) var access = CalendarAccess.denied
    /// A mistake in the config's list of calendars.
    public private(set) var problem: String?

    private let store = EKEventStore()
    private var lastRead: Date?
    private var lastWanted: [String] = []
    private var wasAllowed = false

    public override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(changed), name: .EKEventStoreChanged, object: store)
    }

    /// Shows the macOS prompt if it was never answered.
    public func requestAccess() {
        guard EKEventStore.authorizationStatus(for: .event) == .notDetermined else { return }
        // A completion handler, because awaiting the store would hand it to another thread.
        store.requestFullAccessToEvents { @Sendable _, _ in }
    }

    /// Call about once a second. Reads the calendar only when something may have changed.
    public func refresh(now: Date, wanted: [String]) {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            wasAllowed = false
            access = .denied
            problem = nil
            return
        }
        if !wasAllowed {
            wasAllowed = true
            lastRead = nil
            // A store opened before access was given keeps seeing nothing.
            store.reset()
        }
        let isFresh = lastRead.map { (0..<Self.readInterval).contains(now.timeIntervalSince($0)) } ?? false
        if isFresh && wanted == lastWanted { return }
        lastRead = now
        lastWanted = wanted
        read(now: now, wanted: wanted)
    }

    @objc nonisolated private func changed() {
        Task { @MainActor in lastRead = nil }
    }

    private func read(now: Date, wanted: [String]) {
        let calendars = store.calendars(for: .event)
        guard calendars.contains(where: { $0.type == .calDAV || $0.type == .exchange }) else {
            note(.noAccount)
            problem = nil
            return
        }
        let choice = chooseCalendars(calendars.map(\.title), wanted: wanted)
        problem = choice.problem
        let today = Calendar.current.startOfDay(for: now)
        guard let start = Calendar.current.date(byAdding: .day, value: -1, to: today),
              let end = Calendar.current.date(byAdding: .day, value: 2, to: today)
        else { return }
        let period = store.predicateForEvents(withStart: start, end: end, calendars: choice.indices.map { calendars[$0] })
        note(.allowed(store.events(matching: period).compactMap { CalendarEntry($0).meeting }))
    }

    private func note(_ new: CalendarAccess) {
        if new != access {
            switch new {
            case .allowed(let events): logger.notice("Calendar read: \(events.count) events")
            case .noAccount: logger.notice("No calendar account on this Mac")
            case .denied: break
            }
        }
        access = new
    }
}

/// The parts of a calendar event that decide whether it is a meeting.
struct CalendarEntry {
    struct Person {
        var isMe = false
        var isRoom = false
        var declined = false
    }

    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool
    var isCancelled: Bool
    var people: [Person]
    /// Places a call link may be in, best first.
    var texts: [String]

    /// Nil if the event should never be shown.
    var meeting: MeetingEvent? {
        guard !isAllDay, !isCancelled, !people.contains(where: { $0.isMe && $0.declined }) else { return nil }
        return MeetingEvent(
            title: title, start: start, end: end,
            hasOthers: people.contains { !$0.isMe && !$0.isRoom }, link: meetingLink(in: texts)
        )
    }
}

extension CalendarEntry {
    init(_ event: EKEvent) {
        title = event.title ?? ""
        start = event.startDate
        end = event.endDate
        isAllDay = event.isAllDay
        isCancelled = event.status == .canceled
        people = (event.attendees ?? []).map {
            Person(
                isMe: $0.isCurrentUser,
                isRoom: $0.participantType == .room || $0.participantType == .resource,
                declined: $0.participantStatus == .declined
            )
        }
        texts = [event.url?.absoluteString, event.location, event.notes].compactMap { $0 }
    }
}

struct CalendarChoice: Equatable {
    var indices: [Int]
    var problem: String?
}

/// Picks calendars by name. All of them count if no name is given or none of the names exist.
func chooseCalendars(_ titles: [String], wanted: [String]) -> CalendarChoice {
    let named = titles.indices.filter { wanted.contains(titles[$0]) }
    let missing = wanted.first { !titles.contains($0) }
    return CalendarChoice(
        indices: named.isEmpty ? Array(titles.indices) : named,
        problem: missing.map { "There is no calendar named \"\($0)\"." }
    )
}
