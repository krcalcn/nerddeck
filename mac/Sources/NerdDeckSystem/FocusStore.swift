import NerdDeckCore
import Foundation

/// Keeps the focus timer across restarts and rings when it ends.
@MainActor
public final class FocusStore {
    private static let key = "focusTimer"

    private let defaults: UserDefaults
    private let ring: () -> Void
    private var timer: FocusTimer

    public init(defaults: UserDefaults = .standard, ring: @escaping () -> Void) {
        self.defaults = defaults
        self.ring = ring
        timer = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(FocusTimer.self, from: $0) } ?? FocusTimer()
    }

    public func state(now: Date) -> FocusState {
        timer.state(now: now)
    }

    public func tap(now: Date, minutes: Int) {
        timer.tap(now: now, minutes: minutes)
        save()
    }

    /// Call about once a second.
    public func refresh(now: Date) {
        guard timer.finishIfDue(now: now) else { return }
        save()
        ring()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(timer), forKey: Self.key)
    }
}
