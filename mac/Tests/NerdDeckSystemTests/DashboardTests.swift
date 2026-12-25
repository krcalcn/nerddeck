import NerdDeckCore
import Foundation
import Testing
@testable import NerdDeckSystem

@MainActor
private final class Deck {
    var muted = false
    var access = CalendarAccess.allowed([])
    var opened: [URL] = []
    var scripts: [String] = []
    let reports = FileManager.default.temporaryDirectory.appending(path: "nerddeck-dashboard-\(UUID().uuidString)")
    let claude: ClaudeSource
    private(set) var dashboard: Dashboard!

    init() {
        claude = ClaudeSource(folder: reports)
        dashboard = Dashboard(
            isMuted: { [unowned self] in muted },
            calendar: { [unowned self] in access },
            spotify: Spotify(
                notification: .init("nerddeck-dashboard"), isRunning: { true },
                runScript: { [unowned self] in scripts.append($0); return "playing\nArtist\nSong" }
            ),
            focus: FocusStore(defaults: MemoryDefaults(), ring: {}),
            focusMinutes: { 50 },
            claude: claude,
            runner: ActionRunner(logDirectory: FileManager.default.temporaryDirectory, toggleMic: { [unowned self] in muted.toggle() }),
            open: { [unowned self] in opened.append($0) }
        )
    }
}

@MainActor
@Test func theDashboardShowsTheClockAndWhetherTheMicIsMuted() async throws {
    let deck = Deck()
    let now = Date()
    #expect(deck.dashboard.state(now: now).clock == clockView(now: now, calendar: .current, muted: false))
    try await deck.dashboard.perform(.button(.toggleMic, hold: false))
    #expect(deck.dashboard.state(now: now).clock.muted)
}

@MainActor
@Test func theSpotifyButtonControlsSpotify() async throws {
    let deck = Deck()
    try await deck.dashboard.perform(.button(.spotify, hold: true))
    #expect(deck.scripts.count == 1 && deck.scripts[0].contains("next track"))
}

@MainActor
@Test func theFocusButtonUsesTheMinutesFromTheConfig() async throws {
    let deck = Deck()
    #expect(deck.dashboard.state(now: Date()).focus == .idle)
    try await deck.dashboard.perform(.button(.focus, hold: false))
    guard case .running(let left) = deck.dashboard.state(now: Date()).focus else {
        Issue.record("the timer did not start")
        return
    }
    #expect((2990...3000).contains(left))
    try await deck.dashboard.perform(.button(.focus, hold: false))
    #expect(deck.dashboard.state(now: Date()).focus == .idle)
}

@MainActor
@Test func tappingTheMeetingOpensWhatTheCardShowed() async throws {
    let deck = Deck()
    let now = Date()
    let link = URL(string: "https://zoom.us/j/1")!
    deck.access = .allowed([MeetingEvent(title: "Review", start: now + 60, end: now + 600, hasOthers: true, link: link)])
    #expect(deck.dashboard.state(now: now).meeting == MeetingView(title: "Review", when: "in 1 min", kind: .soon, canJoin: true))
    deck.access = .allowed([])
    try await deck.dashboard.perform(.openMeeting)
    #expect(deck.opened == [link])
    _ = deck.dashboard.state(now: now)
    try await deck.dashboard.perform(.openMeeting)
    #expect(deck.opened.last?.lastPathComponent == "Calendar.app")
}

@MainActor
@Test(arguments: [(CalendarAccess.denied, "Privacy_Calendars"), (.noAccount, "Internet-Accounts")])
func missingAccessOpensTheRightSettings(access: CalendarAccess, page: String) async throws {
    let deck = Deck()
    deck.access = access
    _ = deck.dashboard.state(now: Date())
    try await deck.dashboard.perform(.openMeeting)
    #expect(deck.opened.count == 1 && deck.opened[0].absoluteString.contains(page))
}

@MainActor
@Test func tappingTheClaudeCornerOpensTheSessionsApp() async throws {
    let deck = Deck()
    defer { try? FileManager.default.removeItem(at: deck.reports) }
    let now = Date()
    try FileManager.default.createDirectory(at: deck.reports, withIntermediateDirectories: true)
    try Data("\(now.timeIntervalSince1970 - 1) done com.apple.Terminal\n".utf8).write(to: deck.reports.appending(path: "a"))
    deck.claude.refresh(now: now)
    #expect(deck.dashboard.state(now: now).claude == .done)
    try await deck.dashboard.perform(.openClaude)
    #expect(deck.opened.map(\.lastPathComponent) == ["Terminal.app"])
    #expect(deck.dashboard.state(now: now).claude == .none)
    try await deck.dashboard.perform(.openClaude)
    #expect(deck.opened.count == 1)
}
