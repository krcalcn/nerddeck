import Foundation

public let mostButtons = 4

public struct DeckConfig: Equatable, Sendable {
    public var buttons: [ButtonConfig]
    public var focusMinutes: Int
    public var focusShortcuts: FocusShortcuts?
    /// Names of the calendars that count. Empty means all of them.
    public var calendars: [String]
    public var layout: Layout
    public var theme: Theme

    public init(
        buttons: [ButtonConfig], focusMinutes: Int = 25, calendars: [String] = [],
        layout: Layout = .today, theme: Theme = .midnight, focusShortcuts: FocusShortcuts? = nil
    ) {
        self.buttons = buttons
        self.focusMinutes = focusMinutes
        self.calendars = calendars
        self.layout = layout
        self.theme = theme
        self.focusShortcuts = focusShortcuts
    }
}

/// Names of the shortcuts that turn macOS Focus on and off with the focus timer.
public struct FocusShortcuts: Equatable, Sendable {
    public var on, off: String

    public init(on: String, off: String) {
        (self.on, self.off) = (on, off)
    }
}

public struct ButtonConfig: Equatable, Sendable {
    public var label: String
    /// Replaces the theme's color.
    public var color: String?
    public var action: Action
    public var confirm: Bool

    public init(label: String, color: String? = nil, action: Action, confirm: Bool = false) {
        self.label = label
        self.color = color
        self.action = action
        self.confirm = confirm
    }
}

public enum Action: Equatable, Sendable {
    case app(name: String)
    case script(path: String)
    case shortcut(KeyCombo)
    case toggleMic
    case spotify
    case focus
    case link(URL)
}

public struct ConfigError: Error, Equatable {
    public let message: String

    public init(message: String) {
        self.message = message
    }
}

public func parseConfig(_ data: Data) throws -> DeckConfig {
    let raw: RawConfig
    do {
        raw = try JSONDecoder().decode(RawConfig.self, from: data)
    } catch DecodingError.typeMismatch(_, let context), DecodingError.valueNotFound(_, let context) {
        throw ConfigError(message: "The config has the wrong kind of value at \(describe(context.codingPath)).")
    } catch {
        throw ConfigError(message: "The config is not valid JSON.")
    }
    guard let buttons = raw.buttons else {
        throw ConfigError(message: "The config needs \"buttons\".")
    }
    guard buttons.count <= mostButtons else {
        throw ConfigError(message: "There are \(buttons.count) buttons; the most is \(mostButtons).")
    }
    let focusMinutes = raw.focusMinutes ?? 25
    guard (1...180).contains(focusMinutes) else {
        throw ConfigError(message: "\"focusMinutes\" must be from 1 to 180.")
    }
    return DeckConfig(
        buttons: try buttons.enumerated().map { try readButton($1, number: $0 + 1) },
        focusMinutes: focusMinutes,
        calendars: raw.calendars ?? [],
        layout: try choose(raw.layout, from: Layout.all, named: \.name, kind: "layout"),
        theme: try choose(raw.theme, from: Theme.all, named: \.name, kind: "theme"),
        focusShortcuts: try raw.focusShortcuts.map(readFocusShortcuts)
    )
}

private func readFocusShortcuts(_ raw: RawFocusShortcuts) throws -> FocusShortcuts {
    func name(_ raw: String?) throws -> String {
        guard let raw, !raw.allSatisfy(\.isWhitespace) else {
            throw ConfigError(message: "\"focusShortcuts\" needs the names of two shortcuts, \"on\" and \"off\".")
        }
        return raw
    }
    return FocusShortcuts(on: try name(raw.on), off: try name(raw.off))
}

/// The first choice is the default.
private func choose<Choice>(_ name: String?, from all: [Choice], named: (Choice) -> String, kind: String) throws -> Choice {
    guard let name else { return all[0] }
    if let match = all.first(where: { named($0).lowercased() == name.lowercased() }) { return match }
    let names = all.map(named)
    throw ConfigError(message:
        "There is no \(kind) \"\(name)\". Choose \(names.dropLast().joined(separator: ", ")) or \(names[names.count - 1]).")
}

private struct RawConfig: Decodable {
    var buttons: [RawButton]?
    var focusMinutes: Int?
    var focusShortcuts: RawFocusShortcuts?
    var calendars: [String]?
    var layout: String?
    var theme: String?
}

private struct RawFocusShortcuts: Decodable {
    var on, off: String?
}

private struct RawButton: Decodable {
    var label: String?
    var color: String?
    var action: RawAction?
    var confirm: Bool?
}

private struct RawAction: Decodable {
    var type: String?
    var name: String?
    var path: String?
    var keys: String?
    var url: String?
}

private func readButton(_ raw: RawButton, number: Int) throws -> ButtonConfig {
    guard let label = raw.label else {
        throw ConfigError(message: "Button \(number) needs a label.")
    }
    guard let action = raw.action else {
        throw ConfigError(message: "Button \"\(label)\" needs an action.")
    }
    var button = ButtonConfig(label: label, action: try readAction(action, label: label), confirm: raw.confirm ?? false)
    if let color = raw.color {
        guard color.wholeMatch(of: /[0-9A-Fa-f]{6}/) != nil else {
            throw ConfigError(message: "Button \"\(label)\" needs a color like \"4A154B\".")
        }
        button.color = color.uppercased()
    }
    return button
}

private func readAction(_ raw: RawAction, label: String) throws -> Action {
    func need(_ value: String?, _ field: String) throws -> String {
        guard let value, !value.isEmpty else {
            throw ConfigError(message: "Button \"\(label)\" needs a \"\(field)\" in its action.")
        }
        return value
    }
    switch raw.type {
    case "app":
        return .app(name: try need(raw.name, "name"))
    case "script":
        return .script(path: try need(raw.path, "path"))
    case "shortcut":
        let keys = try need(raw.keys, "keys")
        guard let combo = KeyCombo(keys) else {
            throw ConfigError(message: "Button \"\(label)\" has an unknown shortcut \"\(keys)\".")
        }
        return .shortcut(combo)
    case "toggle-mic":
        return .toggleMic
    case "spotify":
        return .spotify
    case "focus":
        return .focus
    case "link":
        guard let url = URL(string: try need(raw.url, "url")), url.scheme != nil else {
            throw ConfigError(message: "Button \"\(label)\" needs a full link, like \"https://example.com\".")
        }
        return .link(url)
    default:
        throw ConfigError(message: "Button \"\(label)\" has an unknown action type \"\(raw.type ?? "")\".")
    }
}

private func describe(_ path: [any CodingKey]) -> String {
    path.reduce(into: "") { text, key in
        if let index = key.intValue {
            text += "[\(index)]"
        } else {
            text += text.isEmpty ? key.stringValue : ".\(key.stringValue)"
        }
    }
}
