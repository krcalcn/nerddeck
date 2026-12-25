import NerdDeckCore
import Foundation
import Testing
@testable import NerdDeckSystem

@MainActor
private final class Reports {
    let folder = FileManager.default.temporaryDirectory.appending(path: "nerddeck-claude-\(UUID().uuidString)")
    let now = Date()

    deinit { try? FileManager.default.removeItem(at: folder) }

    func add(_ session: String, _ state: String, secondsAgo: Double = 10, app: String = "com.example.term") throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: session)
        let earlier = (try? Data(contentsOf: file)) ?? Data()
        try (earlier + Data("\(now.timeIntervalSince1970 - secondsAgo) \(state) \(app)\n".utf8)).write(to: file)
    }

    func exists(_ session: String) -> Bool {
        FileManager.default.fileExists(atPath: folder.appending(path: session).path)
    }
}

@MainActor
@Test func theSourceFollowsTheReports() throws {
    let reports = Reports()
    let source = ClaudeSource(folder: reports.folder)
    source.refresh(now: reports.now)
    #expect(source.kind == .none, "no folder yet")
    try reports.add("a", "working")
    source.refresh(now: reports.now)
    #expect(source.kind == .working)
    try reports.add("a", "needs", secondsAgo: 5)
    source.refresh(now: reports.now)
    #expect(source.kind == .needs)
}

@MainActor
@Test func aTapClearsOneSessionUntilItHasNewerNews() throws {
    let reports = Reports()
    let source = ClaudeSource(folder: reports.folder)
    try reports.add("a", "done", secondsAgo: 10, app: "com.example.first")
    try reports.add("b", "done", secondsAgo: 20, app: "com.example.second")
    source.refresh(now: reports.now)
    #expect(source.tap(now: reports.now) == "com.example.first")
    #expect(source.kind == .done, "the other session is still done")
    #expect(source.tap(now: reports.now) == "com.example.second")
    #expect(source.kind == .none)

    let restarted = ClaudeSource(folder: reports.folder)
    restarted.refresh(now: reports.now)
    #expect(restarted.kind == .none, "a restart must not bring it back")
    try reports.add("a", "needs", secondsAgo: -1)
    restarted.refresh(now: reports.now + 2)
    #expect(restarted.kind == .needs)
}

@MainActor
@Test func aTapWhileWorkingOnlyOpensTheApp() throws {
    let reports = Reports()
    let source = ClaudeSource(folder: reports.folder)
    try reports.add("a", "working")
    source.refresh(now: reports.now)
    #expect(source.tap(now: reports.now) == "com.example.term")
    #expect(source.kind == .working)
}

@MainActor
@Test func aTapWithNothingToShowOpensNothing() {
    #expect(ClaudeSource(folder: Reports().folder).tap(now: Date()) == nil)
}

@MainActor
@Test func anUnknownAppMeansTheClaudeApp() throws {
    let reports = Reports()
    let source = ClaudeSource(folder: reports.folder)
    try reports.add("a", "done", app: "-")
    source.refresh(now: reports.now)
    #expect(source.tap(now: reports.now) == "com.anthropic.claudefordesktop")
}

@MainActor
@Test func oldReportsAreDeleted() throws {
    let reports = Reports()
    try reports.add("old", "done", secondsAgo: 13 * 3600)
    try reports.add("new", "working")
    let old = reports.folder.appending(path: "old")
    try FileManager.default.setAttributes([.modificationDate: reports.now - 13 * 3600], ofItemAtPath: old.path)
    ClaudeSource(folder: reports.folder).refresh(now: reports.now)
    #expect(!reports.exists("old") && reports.exists("new"))
}

@MainActor
@Test func aLongReportIsReadFromItsEnd() throws {
    let reports = Reports()
    try reports.add("a", "working")
    let file = reports.folder.appending(path: "a")
    let line = try Data(contentsOf: file)
    try Data(repeatElement(line, count: 5000).joined()).write(to: file)
    try reports.add("a", "done", secondsAgo: 1)
    let source = ClaudeSource(folder: reports.folder)
    source.refresh(now: reports.now)
    #expect(source.kind == .done)
}
