import Foundation
import Testing
@testable import NerdDeckSystem

/// Mutes and unmutes this Mac's real microphones. Run with NERDDECK_MIC=1, and not during a call.
@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["NERDDECK_MIC"] == "1"))
func realMicsMuteAndComeBack() throws {
    let mics = Microphones()
    try #require(!mics.isMuted, "unmute first, so the test leaves everything as it was")
    let start = ContinuousClock.now
    let muted = Result { try mics.toggle() }
    #expect(mics.isMuted)
    let unmuted = Result { try mics.toggle() }
    #expect(!mics.isMuted)
    print("two toggles took", ContinuousClock.now - start)
    try muted.get()
    try unmuted.get()
}
