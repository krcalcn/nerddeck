import NerdDeckCore
import Foundation
import Testing
@testable import NerdDeckSystem

/// A temporary folder with scripts in it, removed afterwards.
private final class Sandbox: Sendable {
    let folder: URL
    let runner: ActionRunner
    var logs: URL { folder.appending(path: "logs") }

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "nerddeck-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        runner = ActionRunner(logDirectory: folder.appending(path: "logs"), toggleMic: {})
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    func script(_ name: String, _ body: String, mode: Int = 0o755) throws -> String {
        let url = folder.appending(path: name)
        try Data("#!/bin/sh\n\(body)\n".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
        return url.path
    }

    func failure(_ action: Action) async -> String? {
        do {
            try await runner.run(action)
            return nil
        } catch {
            return (error as? ActionFailure)?.message ?? "unexpected: \(error)"
        }
    }

    func log(_ name: String) -> String? {
        try? String(contentsOf: logs.appending(path: name), encoding: .utf8)
    }
}

@Test func aScriptThatExitsWithZeroSucceeds() async throws {
    let box = try Sandbox()
    #expect(await box.failure(.script(path: try box.script("ok.sh", "exit 0"))) == nil)
}

@Test func aFailingScriptReportsItsExitCode() async throws {
    let box = try Sandbox()
    #expect(await box.failure(.script(path: try box.script("bad.sh", "exit 3"))) == "bad.sh exited with code 3.")
}

@Test func aKilledScriptReportsTheSignal() async throws {
    let box = try Sandbox()
    #expect(await box.failure(.script(path: try box.script("dead.sh", "kill -9 $$"))) == "dead.sh was stopped by signal 9.")
}

@Test func aMissingScriptIsReported() async throws {
    let box = try Sandbox()
    #expect(await box.failure(.script(path: "/nowhere/x.sh")) == "/nowhere/x.sh does not exist.")
    #expect(await box.failure(.script(path: box.folder.path)) == "\(box.folder.path) is a folder, not a script.")
}

@Test func aScriptWithoutPermissionSaysHowToFixIt() async throws {
    let box = try Sandbox()
    let path = try box.script("plain.sh", "exit 0", mode: 0o644)
    #expect(await box.failure(.script(path: path)) == "\(path) is not executable. Run chmod +x on it.")
}

@Test func awkwardPathsAreNotReadAsCommands() async throws {
    let box = try Sandbox()
    let path = try box.script("a b; echo $(hi) 'x\".sh", "echo ran")
    #expect(await box.failure(.script(path: path)) == nil)
    #expect(box.log("a b; echo $(hi) 'x\".sh.log") == "ran\n")
}

@Test func aTildeMeansTheHomeFolder() async throws {
    let box = try Sandbox()
    let missing = "nerddeck-missing-\(UUID().uuidString)"
    #expect(await box.failure(.script(path: "~/\(missing)"))
        == "\(FileManager.default.homeDirectoryForCurrentUser.path)/\(missing) does not exist.")
}

@Test func outputGoesToTheLogAndIsReplacedEachRun() async throws {
    let box = try Sandbox()
    let path = try box.script("talk.sh", "echo out; echo err >&2")
    #expect(await box.failure(.script(path: path)) == nil)
    #expect(await box.failure(.script(path: path)) == nil)
    #expect(box.log("talk.sh.log") == "out\nerr\n")
}

@Test func aBackgroundChildDoesNotKeepTheTileRunning() async throws {
    let box = try Sandbox()
    let path = try box.script("spawn.sh", "sleep 5 &\nexit 0")
    let start = ContinuousClock.now
    #expect(await box.failure(.script(path: path)) == nil)
    #expect(ContinuousClock.now - start < .seconds(4))
}

@Test func anUnknownAppIsReported() async throws {
    let box = try Sandbox()
    #expect(await box.failure(.app(name: "No Such App")) == #"There is no app named "No Such App" in Applications."#)
}

@Test func appsAreFoundByName() {
    #expect(appURL(named: "Calculator")?.path == "/System/Applications/Calculator.app")
    #expect(appURL(named: "Terminal")?.path == "/System/Applications/Utilities/Terminal.app")
    #expect(appURL(named: "../System/Applications/Calculator") == nil)
}

@Test func aLinkNothingCanOpenIsReported() async throws {
    let sandbox = try Sandbox()
    #expect(await sandbox.failure(.link(URL(string: "nerddeck-no-such-app://hello")!))
        == "No app on this Mac opens \"nerddeck-no-such-app\" links.")
}
