import NerdDeckCore
import Foundation
import Testing
@testable import NerdDeckSystem

private func scratchFolder() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "nerddeck-config-\(UUID().uuidString)/nerddeck")
}

private func json(_ label: String) -> Data {
    Data(#"{"buttons":[{"label":"\#(label)","action":{"type":"toggle-mic"}}]}"#.utf8)
}

private func labels(_ config: DeckConfig?) -> [String]? {
    config?.buttons.map(\.label)
}

@MainActor
private func store(with data: Data) throws -> ConfigStore {
    let folder = scratchFolder()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try data.write(to: folder.appending(path: "config.json"))
    return ConfigStore(folder: folder)
}

@MainActor
@Test func aMissingConfigIsCreatedWithTheStarterButtons() throws {
    let store = ConfigStore(folder: scratchFolder())
    #expect(store.lastError == nil)
    #expect(labels(store.config) == ["Mic", "Spotify", "Focus", "Confetti"])
    #expect(try parseConfig(Data(contentsOf: store.file)) == store.config)
}

@MainActor
@Test func anExistingConfigIsNeverOverwritten() throws {
    let store = try store(with: json("Mine"))
    #expect(labels(store.config) == ["Mine"])
    #expect(try Data(contentsOf: store.file) == json("Mine"))
}

@MainActor
@Test func aConfigThatStartsBrokenIsLeftAloneAndReported() throws {
    let store = try store(with: Data("{".utf8))
    #expect(store.lastError == "The config is not valid JSON.")
    #expect(labels(store.config) == ["Mic", "Spotify", "Focus", "Confetti"], "the board must not lose its Mic button")
    #expect(try Data(contentsOf: store.file) == Data("{".utf8))
}

@MainActor
@Test func editsAreNoticedOnceHoweverTheyAreSaved() throws {
    let store = try store(with: json("One"))
    #expect(store.check() == nil)

    try json("Two").write(to: store.file, options: .atomic)
    #expect(labels(store.check()) == ["Two"])
    #expect(store.check() == nil)

    let handle = try FileHandle(forWritingTo: store.file)
    try handle.truncate(atOffset: 0)
    try handle.write(contentsOf: json("Six"))
    try handle.close()
    #expect(labels(store.check()) == ["Six"])
    #expect(labels(store.config) == ["Six"])
}

@MainActor
@Test func aBrokenEditKeepsTheLastGoodButtons() throws {
    let store = try store(with: json("Good"))
    try Data("{".utf8).write(to: store.file)
    #expect(store.check() == nil)
    #expect(store.lastError == "The config is not valid JSON.")
    #expect(labels(store.config) == ["Good"])

    try json("Good").write(to: store.file)
    #expect(store.check() == nil, "nothing changed, so the screen need not be sent again")
    #expect(store.lastError == nil)
}

@MainActor
@Test func aDeletedConfigIsReportedAndNotReplaced() throws {
    let store = try store(with: json("Good"))
    try FileManager.default.removeItem(at: store.file)
    #expect(store.check() == nil)
    #expect(store.lastError == "The config file is missing.")
    #expect(labels(store.config) == ["Good"])
    #expect(!FileManager.default.fileExists(atPath: store.file.path))
}
