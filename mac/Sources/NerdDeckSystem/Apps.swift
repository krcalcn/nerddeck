import Foundation

private let appFolders = [
    "/Applications",
    FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications").path,
    "/System/Applications",
    "/System/Applications/Utilities",
]

/// Finds an installed app by the name shown in Finder, without ".app".
public func appURL(named name: String) -> URL? {
    guard !name.contains("/") else { return nil }
    return appFolders.lazy
        .map { URL(filePath: "\($0)/\(name).app") }
        .first { FileManager.default.fileExists(atPath: $0.path) }
}
