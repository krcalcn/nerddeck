import AppKit
import NerdDeckCore
import Foundation
import Testing
@testable import NerdDeckSystem

@Test(arguments: [
    (["Player State": "Playing", "Artist": "Sezen Aksu", "Name": "Hadi Bakalım"], SongView(text: "Sezen Aksu - Hadi Bakalım", playing: true)),
    (["Player State": "Paused", "Artist": "Artist", "Name": "Song"], SongView(text: "Artist - Song", playing: false)),
    (["Player State": "Playing", "Artist": "", "Name": "Episode"], SongView(text: "Episode", playing: true)),
    (["Player State": "Playing", "Name": "Episode"], SongView(text: "Episode", playing: true)),
    (["Player State": "Stopped", "Artist": "Artist", "Name": "Song"], SongView()),
    (["Player State": "Playing"], SongView()),
    ([:], SongView()),
])
func theSongLineFollowsSpotify(info: [String: String], expected: SongView) {
    #expect(songView(from: info) == expected)
}

@MainActor
private final class Player {
    let name = Notification.Name("nerddeck-test-\(UUID().uuidString)")
    var isRunning = true
    var answer = ""
    var failure: ActionFailure?
    var scripts: [String] = []
    private(set) var spotify: Spotify!

    init(isRunning: Bool = true, answer: String = "") {
        self.isRunning = isRunning
        self.answer = answer
        spotify = Spotify(
            notification: name,
            isRunning: { [unowned self] in self.isRunning },
            runScript: { [unowned self] script in
                scripts.append(script)
                if let failure { throw failure }
                return self.answer
            }
        )
    }

    func post(_ info: [String: String]) {
        DistributedNotificationCenter.default().postNotificationName(name, object: nil, userInfo: info, deliverImmediately: true)
    }

    func shows(_ song: SongView) async -> Bool {
        for _ in 0..<200 {
            if spotify.song == song { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }
}

@MainActor
@Test func aPlaybackNotificationChangesTheSong() async {
    let player = Player()
    player.post(["Player State": "Playing", "Artist": "A", "Name": "B"])
    #expect(await player.shows(SongView(text: "A - B", playing: true)))
    player.isRunning = false
    #expect(player.spotify.song == SongView(), "a closed Spotify shows no song")
}

@MainActor
@Test func theSongIsAskedForOnlyIfSpotifyIsAlreadyOpen() async {
    let closed = Player(isRunning: false)
    await closed.spotify.askForSong()
    #expect(closed.scripts.isEmpty)
    let open = Player(answer: "paused\nArtist\nSong\n")
    await open.spotify.askForSong()
    #expect(open.scripts.count == 1)
    #expect(open.spotify.song == SongView(text: "Artist - Song", playing: false))
}

@MainActor
@Test func aTapPlaysOrPausesAndAHoldSkips() async throws {
    let player = Player()
    try await player.spotify.press(hold: false)
    try await player.spotify.press(hold: true)
    #expect(player.scripts.count == 2)
    #expect(player.scripts[0].contains("to playpause"))
    #expect(player.scripts[1].contains("to next track"))
}

@Test func aRefusalSaysWhereToAllowIt() {
    #expect(spotifyFailure("execution error: Not authorized to send Apple events to Spotify. (-1743)").message
        == "Allow NerdDeck to control Spotify under System Settings > Privacy & Security > Automation.")
    #expect(spotifyFailure("execution error: AppleEvent timed out. (-1712)").message == "Spotify did not respond.")
}

@Test func scriptsReturnTheirOutput() async throws {
    #expect(try await runAppleScript("return \"a\" & linefeed & \"ş\"") == "a\nş\n")
    await #expect(throws: ActionFailure.self) { try await runAppleScript("error \"no\"") }
}
