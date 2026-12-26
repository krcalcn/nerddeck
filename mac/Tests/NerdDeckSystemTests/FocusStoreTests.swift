import NerdDeckCore
import Foundation
import Testing
@testable import NerdDeckSystem

@MainActor
@Test func theFocusTimerSurvivesARestartAndRingsOnce() {
    let defaults = MemoryDefaults()
    var rings = 0
    let now = Date()

    FocusStore(defaults: defaults, ring: { rings += 1 }).tap(now: now, minutes: 25)
    let restarted = FocusStore(defaults: defaults, ring: { rings += 1 })
    #expect(restarted.state(now: now + 60) == .running(left: 1440))
    restarted.refresh(now: now + 60)
    #expect(rings == 0)
    restarted.refresh(now: now + 1500)
    restarted.refresh(now: now + 1501)
    #expect(rings == 1)

    let later = FocusStore(defaults: defaults, ring: { rings += 1 })
    later.refresh(now: now + 2000)
    #expect(rings == 1 && later.state(now: now + 2000) == .done)
}

@MainActor
@Test func aDamagedFocusTimerStartsIdle() {
    let defaults = MemoryDefaults()
    defaults.set(Data("{".utf8), forKey: "focusTimer")
    #expect(FocusStore(defaults: defaults, ring: {}).state(now: Date()) == .idle)
}

@MainActor
@Test func theFocusTimerTellsWhenItStartsAndEnds() {
    let defaults = MemoryDefaults()
    var changes: [Bool] = []
    func store() -> FocusStore {
        let store = FocusStore(defaults: defaults, ring: {})
        store.onChange = { changes.append($0) }
        return store
    }
    let now = Date(), timer = store()
    timer.tap(now: now, minutes: 1)
    timer.refresh(now: now + 30)
    #expect(changes == [true])
    timer.tap(now: now + 30, minutes: 1)
    #expect(changes == [true, false], "stopped early")

    timer.tap(now: now + 40, minutes: 1)
    let restarted = store()
    #expect(changes == [true, false, true])
    restarted.refresh(now: now + 200)
    #expect(changes == [true, false, true, false], "it ended while the app was closed")
    restarted.tap(now: now + 201, minutes: 1)
    #expect(changes.count == 4, "clearing Done changes nothing")
}
