import Foundation

public struct ClaudeSession: Equatable, Sendable {
    public var id: String
    public var state: ClaudeKind
    public var at: Date
    /// Bundle identifier of the app the session runs in, if known.
    public var app: String?

    public init(id: String, state: ClaudeKind, at: Date, app: String?) {
        self.id = id
        self.state = state
        self.at = at
        self.app = app
    }
}

/// Reads lines of "<unix time> <state> <app or ->". The newest one counts, and damaged ones are skipped.
public func claudeSession(id: String, lines: String) -> ClaudeSession? {
    var newest: ClaudeSession?
    for line in lines.split(separator: "\n") {
        let fields = line.split(separator: " ", omittingEmptySubsequences: false)
        guard fields.count == 3, let time = Double(fields[0]), time.isFinite,
              let state = fields[1] == "idle" ? ClaudeKind.none : ClaudeKind(rawValue: String(fields[1]))
        else { continue }
        let at = Date(timeIntervalSince1970: time)
        // Lines can be out of order, because each is written by a program of its own.
        if let newest, at < newest.at { continue }
        newest = ClaudeSession(id: id, state: state, at: at, app: fields[2] == "-" ? nil : String(fields[2]))
    }
    return newest
}

/// The session to show: one that needs an answer, then one that is done, then one that is working.
public func mostUrgent(_ sessions: [ClaudeSession], now: Date) -> ClaudeSession? {
    func urgency(_ session: ClaudeSession) -> Int {
        // A crash may report nothing, so old news is forgotten.
        let age = now.timeIntervalSince(session.at)
        switch session.state {
        case .needs: return age < 12 * 3600 ? 3 : 0
        case .done: return age < 12 * 3600 ? 2 : 0
        case .working: return age < 2 * 3600 ? 1 : 0
        case .none: return 0
        }
    }
    return sessions.filter { urgency($0) > 0 }.max { (urgency($0), $0.at) < (urgency($1), $1.at) }
}
