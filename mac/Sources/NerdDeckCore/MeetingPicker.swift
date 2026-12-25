import Foundation

public struct MeetingEvent: Equatable, Sendable {
    public var title: String
    public var start: Date
    public var end: Date
    public var hasOthers: Bool
    public var link: URL?

    public init(title: String, start: Date, end: Date, hasOthers: Bool, link: URL?) {
        self.title = title
        self.start = start
        self.end = end
        self.hasOthers = hasOthers
        self.link = link
    }
}

public enum CalendarAccess: Equatable, Sendable {
    case allowed([MeetingEvent])
    case denied
    case noAccount
}

/// What a tap on the meeting opens.
public enum MeetingTarget: Equatable, Sendable {
    case join(URL)
    case openCalendar
    case openPrivacySettings
    case openAccounts
}

public func nextMeeting(_ access: CalendarAccess, now: Date, calendar: Calendar) -> (view: MeetingView, target: MeetingTarget) {
    switch access {
    case .denied: return (MeetingView(title: "Allow Calendar access"), .openPrivacySettings)
    case .noAccount: return (MeetingView(title: "Add your calendar"), .openAccounts)
    case .allowed(let events):
        guard let (event, when, kind) = pick(events, now: now, calendar: calendar) else {
            return (MeetingView(title: "No meetings"), .openCalendar)
        }
        let title = screenText(event.title)
        return (
            MeetingView(title: title.isEmpty ? "Meeting" : title, when: when, kind: kind, canJoin: event.link != nil),
            event.link.map(MeetingTarget.join) ?? .openCalendar
        )
    }
}

private func pick(_ events: [MeetingEvent], now: Date, calendar: Calendar) -> (MeetingEvent, when: String, MeetingView.Kind)? {
    let meetings = events.filter { $0.end > now && ($0.hasOthers || $0.link != nil) }
    // Of two that start together, the one that can be joined comes first.
    let next = meetings.filter { $0.start > now }.min {
        $0.start != $1.start ? $0.start < $1.start : $0.link != nil && $1.link == nil
    }
    let current = meetings.filter { $0.start <= now }.max {
        $0.start != $1.start ? $0.start < $1.start : $0.link == nil && $1.link != nil
    }
    func minutes(until date: Date) -> Int { Int((date.timeIntervalSince(now) / 60).rounded(.up)) }

    if let next, minutes(until: next.start) <= 5 {
        return (next, "in \(minutes(until: next.start)) min", .soon)
    }
    if let current {
        let justStarted = now.timeIntervalSince(current.start) < 5 * 60
        return (current, "\(minutes(until: current.end)) min left", justStarted ? .now : .normal)
    }
    guard let next else { return nil }
    if minutes(until: next.start) <= 60 {
        return (next, "in \(minutes(until: next.start)) min", .normal)
    }
    let time = clockView(now: next.start, calendar: calendar, muted: false).time
    if calendar.isDate(next.start, inSameDayAs: now) { return (next, "at \(time)", .normal) }
    guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
          calendar.isDate(next.start, inSameDayAs: tomorrow)
    else { return nil }
    return (next, "Tomorrow \(time)", .dim)
}
