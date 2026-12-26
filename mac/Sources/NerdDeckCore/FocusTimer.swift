import Foundation

/// A countdown that is only an end time, so it keeps counting through sleep and restarts.
public struct FocusTimer: Codable, Equatable, Sendable {
    private var end: Date?
    private var isFinished = false

    public init() {}

    /// Stays true until `finishIfDue` has noticed the end.
    public var isRunning: Bool { end != nil }

    /// Starts the timer, or clears it if it is running or finished.
    public mutating func tap(now: Date, minutes: Int) {
        if end == nil && !isFinished {
            end = now + TimeInterval(minutes * 60)
        } else {
            self = FocusTimer()
        }
    }

    /// Returns true once, when the timer ends.
    public mutating func finishIfDue(now: Date) -> Bool {
        guard let end, now >= end else { return false }
        self.end = nil
        isFinished = true
        return true
    }

    public func state(now: Date) -> FocusState {
        if isFinished { return .done }
        guard let end else { return .idle }
        let left = Int(end.timeIntervalSince(now).rounded(.up))
        return left > 0 ? .running(left: left) : .done
    }
}
