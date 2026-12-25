import NerdDeckCore
import Foundation
import Testing
@testable import NerdDeckSystem

private final class FakeMic: InputDevice {
    let id: String
    let isReal: Bool
    var isSelected: Bool
    var isInUse: Bool
    var muted: Bool?
    var volume: Float?
    var isStuck = false

    init(_ id: String, muted: Bool? = false, volume: Float? = 0.8, selected: Bool = false, inUse: Bool = false, real: Bool = true) {
        self.id = id
        self.muted = muted
        self.volume = volume
        isSelected = selected
        isInUse = inUse
        isReal = real
    }

    var isSilent: Bool { muted == true || volume == 0 }

    func readMute() -> Bool? { muted }
    func readVolume() -> Float? { volume }

    func write(mute: Bool) -> Bool {
        if !isStuck { muted = mute }
        return !isStuck
    }

    func write(volume: Float) -> Bool {
        if !isStuck { self.volume = volume }
        return !isStuck
    }
}

@MainActor
private func microphones(_ mics: FakeMic...) -> Microphones {
    Microphones(devices: { mics }, saved: MemoryDefaults())
}

private let cannotMute = ActionFailure(message: "This microphone cannot be muted.")

@MainActor
struct MicrophonesTests {
    @Test(arguments: [(true, 0.8, true), (false, 0, true), (false, 0.8, false), (nil, 0, true), (nil, 0.8, false)] as [(Bool?, Float, Bool)])
    func aMicIsMutedByItsSwitchOrByZeroVolume(muted: Bool?, volume: Float, expected: Bool) {
        #expect(microphones(FakeMic("a", muted: muted, volume: volume, selected: true)).isMuted == expected)
    }

    @Test func aToggleMutesEveryRealMicAndAnotherUndoesIt() throws {
        let headset = FakeMic("headset", volume: 0.8, selected: true), builtIn = FakeMic("built-in", volume: 0.5)
        let mics = microphones(headset, builtIn)
        try mics.toggle()
        #expect(mics.isMuted && headset.muted == true && builtIn.muted == true)
        #expect(headset.volume == 0.8 && builtIn.volume == 0.5)
        try mics.toggle()
        #expect(!mics.isMuted && headset.muted == false && builtIn.muted == false)
    }

    @Test func micsWithoutASwitchGetTheirOwnVolumesBack() throws {
        let one = FakeMic("one", muted: nil, volume: 0.8, selected: true), two = FakeMic("two", muted: nil, volume: 0.5)
        let mics = microphones(one, two)
        try mics.toggle()
        #expect(mics.isMuted && one.volume == 0 && two.volume == 0)
        try mics.toggle()
        #expect(one.volume == 0.8 && two.volume == 0.5)
    }

    @Test func aRepeatedMuteDoesNotForgetTheVolume() throws {
        let quiet = FakeMic("quiet", muted: nil, volume: 0.5), selected = FakeMic("selected", selected: true)
        let mics = microphones(selected, quiet)
        try mics.toggle()
        selected.muted = false
        selected.isSelected = false
        let other = quiet
        other.isSelected = true
        selected.isInUse = true
        mics.refresh()
        #expect(!mics.isMuted)
        try mics.toggle()
        try mics.toggle()
        #expect(quiet.volume == 0.5)
    }

    @Test func anUnknownEarlierVolumeBecomesAUsableOne() throws {
        let mic = FakeMic("a", muted: nil, volume: 0, selected: true)
        try microphones(mic).toggle()
        #expect(mic.volume == 0.75)
    }

    @Test func unmutingClearsBothTheSwitchAndAZeroVolume() throws {
        let mic = FakeMic("a", muted: true, volume: 0, selected: true)
        try microphones(mic).toggle()
        #expect(!mic.isSilent)
    }

    @Test(arguments: [(true, false), (false, true)])
    func anotherLiveMicOnlyCountsWhileInUse(inUse: Bool, expected: Bool) {
        let mics = microphones(FakeMic("a", muted: true, selected: true), FakeMic("b", inUse: inUse))
        #expect(mics.isMuted == expected)
    }

    @Test func aVirtualInputInUseIsIgnored() throws {
        let virtual = FakeMic("virtual", muted: nil, volume: nil, inUse: true, real: false)
        let mics = microphones(FakeMic("a", selected: true), virtual)
        try mics.toggle()
        #expect(mics.isMuted)
    }

    @Test func behindASelectedVirtualInputEveryRealMicMustBeMuted() throws {
        let virtual = FakeMic("virtual", muted: nil, volume: nil, selected: true, real: false)
        let one = FakeMic("one", muted: true, inUse: true), two = FakeMic("two")
        let mics = microphones(virtual, one, two)
        #expect(!mics.isMuted)
        try mics.toggle()
        #expect(mics.isMuted && one.isSilent && two.isSilent)
    }

    @Test func mutingElsewhereMakesTheOthersMatch() {
        let selected = FakeMic("a", selected: true), other = FakeMic("b")
        let mics = microphones(selected, other)
        selected.muted = true
        mics.refresh()
        #expect(mics.isMuted && other.muted == true)
        selected.muted = false
        mics.refresh()
        #expect(!mics.isMuted && other.muted == true, "one reading is not enough to turn the others on")
        mics.refresh()
        #expect(!mics.isMuted && other.muted == false)
    }

    @Test func aMicThatCannotBeReadIsNotTakenForUnmuted() throws {
        let headset = FakeMic("headset", selected: true), builtIn = FakeMic("built-in")
        let mics = microphones(headset, builtIn)
        try mics.toggle()
        for (muted, volume) in [(nil, nil), (nil, 0.8), (false, 0.8)] as [(Bool?, Float?)] {
            (headset.muted, headset.volume) = (muted, volume)
            mics.refresh()
            #expect(!mics.isMuted, "it must not claim to be muted without knowing")
            #expect(builtIn.muted == true)
            (headset.muted, headset.volume) = (true, 0.8)
            mics.refresh()
            #expect(mics.isMuted)
        }
        (headset.muted, headset.volume) = (nil, nil)
        for _ in 1...3 { mics.refresh() }
        headset.isSelected = false
        builtIn.isSelected = true
        mics.refresh()
        #expect(mics.isMuted && builtIn.muted == true)
    }

    @Test func aNewlySelectedLiveMicEndsTheWarningAndNothingIsChanged() throws {
        let old = FakeMic("old", selected: true), new = FakeMic("new")
        let mics = microphones(old, new)
        try mics.toggle()
        new.muted = false
        old.isSelected = false
        new.isSelected = true
        mics.refresh()
        #expect(!mics.isMuted)
        #expect(old.muted == true && new.muted == false)
    }

    @Test func aMicThatCannotBeMutedIsReported() {
        let mics = microphones(FakeMic("a", muted: nil, volume: nil, selected: true))
        #expect(throws: cannotMute) { try mics.toggle() }
        #expect(!mics.isMuted)
    }

    @Test func aMicThatIgnoresMutingIsReportedOnlyIfItMatters() throws {
        let stuck = FakeMic("stuck")
        stuck.isStuck = true
        let mics = microphones(FakeMic("a", selected: true), stuck)
        try mics.toggle()
        #expect(mics.isMuted)
        stuck.isInUse = true
        mics.refresh()
        #expect(!mics.isMuted)
        #expect(throws: cannotMute) { try mics.toggle() }
    }

    @Test(arguments: [true, false])
    func afterAFailedMuteNoMicIsLeftMuted(behindVirtual: Bool) {
        let virtual = FakeMic("virtual", muted: nil, volume: nil, selected: behindVirtual, real: false)
        let headset = FakeMic("headset", selected: !behindVirtual), quiet = FakeMic("quiet", muted: nil, volume: 0.5)
        let dock = FakeMic("dock", muted: nil, volume: nil, inUse: true)
        let mics = microphones(virtual, headset, quiet, dock)
        for alreadyMuted in [false, true] {
            headset.muted = alreadyMuted
            #expect(throws: cannotMute) { try mics.toggle() }
            #expect(!mics.isMuted && headset.muted == false && quiet.volume == 0.5)
        }
    }

    @Test func aMicThatStaysMutedIsReported() {
        let mic = FakeMic("a", muted: true, selected: true)
        mic.isStuck = true
        #expect(throws: ActionFailure(message: "The microphone did not turn back on.")) { try microphones(mic).toggle() }
    }

    @Test func noMicIsReported() {
        let mics = microphones()
        #expect(!mics.isMuted)
        #expect(throws: ActionFailure(message: "There is no microphone.")) { try mics.toggle() }
    }

    @Test func changesAreAnnouncedOnce() throws {
        let mic = FakeMic("a", selected: true)
        let mics = microphones(mic)
        var heard: [Bool] = []
        mics.onChange = { heard.append($0) }
        try mics.toggle()
        mics.refresh()
        mic.muted = false
        mics.refresh()
        #expect(heard == [true, false])
    }
}
