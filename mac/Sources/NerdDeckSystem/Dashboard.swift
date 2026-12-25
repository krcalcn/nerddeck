import AppKit
import NerdDeckCore
import Foundation

/// Gathers what the board shows and carries out what is touched on it.
@MainActor
public final class Dashboard {
    private let isMuted: () -> Bool
    private let calendar: () -> CalendarAccess
    private let spotify: Spotify
    private let focus: FocusStore
    private let focusMinutes: () -> Int
    private let claude: ClaudeSource
    private let runner: ActionRunner
    private let open: (URL) async throws -> Void
    // Kept from the last time the card was worked out, so a tap opens what was on it.
    private var meetingTarget: MeetingTarget?

    /// - Parameter open: opens a link or an app and brings it to the front.
    public init(
        isMuted: @escaping () -> Bool,
        calendar: @escaping () -> CalendarAccess,
        spotify: Spotify,
        focus: FocusStore,
        focusMinutes: @escaping () -> Int,
        claude: ClaudeSource,
        runner: ActionRunner,
        open: @escaping (URL) async throws -> Void
    ) {
        self.isMuted = isMuted
        self.calendar = calendar
        self.spotify = spotify
        self.focus = focus
        self.focusMinutes = focusMinutes
        self.claude = claude
        self.runner = runner
        self.open = open
    }

    public func state(now: Date) -> DashboardState {
        let (meeting, target) = nextMeeting(calendar(), now: now, calendar: .current)
        meetingTarget = target
        return DashboardState(
            clock: clockView(now: now, calendar: .current, muted: isMuted()),
            claude: claude.kind, meeting: meeting, song: spotify.song, focus: focus.state(now: now)
        )
    }

    public func perform(_ command: Command) async throws {
        switch command {
        case .button(.spotify, let hold): try await spotify.press(hold: hold)
        case .button(.focus, _): focus.tap(now: Date(), minutes: focusMinutes())
        case .button(let action, _): try await runner.run(action)
        case .openMeeting: if let meetingTarget { try await open(url(for: meetingTarget)) }
        case .openClaude:
            guard let app = claude.tap(now: Date()) else { return }
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) else {
                throw ActionFailure(message: "The app this session runs in was not found.")
            }
            try await open(url)
        }
    }

    private func url(for target: MeetingTarget) -> URL {
        switch target {
        case .join(let link): link
        case .openCalendar: URL(filePath: "/System/Applications/Calendar.app")
        case .openPrivacySettings: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!
        case .openAccounts: URL(string: "x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension")!
        }
    }
}
