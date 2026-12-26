import NerdDeckCore
import Foundation
import Testing
@testable import NerdDeckSystem

private let names = FocusShortcuts(on: "Quiet", off: "Loud")

@MainActor
struct MacFocusTests {
    @Test func withoutTheSettingNothingRuns() async {
        var ran: [String] = []
        let focus = MacFocus(shortcuts: { nil }, run: { ran.append($0) })
        focus.set(true)
        await focus.finish()
        #expect(ran.isEmpty && focus.problem == nil)
    }

    @Test func aQuickStopWaitsForTheStart() async {
        var log: [String] = []
        let focus = MacFocus(shortcuts: { names }, run: { name in
            log.append("start \(name)")
            try await Task.sleep(for: .milliseconds(name == "Quiet" ? 50 : 1))
            log.append("end \(name)")
        })
        focus.set(true)
        focus.set(false)
        await focus.finish()
        #expect(log == ["start Quiet", "end Quiet", "start Loud", "end Loud"])
    }

    @Test func aProblemIsShownUntilAShortcutWorksAgain() async {
        var works = false
        let focus = MacFocus(shortcuts: { names }, run: { _ in
            if !works { throw ActionFailure(message: "no") }
        })
        focus.set(true)
        await focus.finish()
        #expect(focus.problem == "no")
        works = true
        focus.set(false)
        await focus.finish()
        #expect(focus.problem == nil)
    }

    @Test func aCommandEndsWellOrFailsOrTakesTooLong() async {
        #expect(await output(of: "/bin/echo", ["hi"], within: .seconds(5)) == ["hi"])
        #expect(await output(of: "/usr/bin/false", [], within: .seconds(5)) == nil)
        #expect(await output(of: "/no/such/command", [], within: .seconds(5)) == nil)
        let start = ContinuousClock.now
        #expect(await output(of: "/bin/sleep", ["30"], within: .milliseconds(200)) == nil)
        #expect(ContinuousClock.now - start < .seconds(5))
    }

    @Test func aMissingShortcutIsToldFromABrokenOne() async throws {
        let command = FileManager.default.temporaryDirectory.appending(path: "nerddeck-shortcuts-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: command) }
        try Data("#!/bin/sh\nif [ $1 = list ]; then echo Broken; echo Works; else [ \"$3\" = Works ]; fi\n".utf8).write(to: command)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: command.path)

        try await runShortcut("Works", with: command.path)
        await #expect(throws: ActionFailure(message: "The shortcut \"Broken\" did not work. Try it in the Shortcuts app.")) {
            try await runShortcut("Broken", with: command.path)
        }
        await #expect(throws: ActionFailure(message: "There is no shortcut named \"Quiet\". Create it in the Shortcuts app.")) {
            try await runShortcut("Quiet", with: command.path)
        }
    }
}
