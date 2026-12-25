public struct KeyCombo: Equatable, Sendable {
    public enum Modifier: Sendable {
        case command, shift, option, control
    }

    public let modifiers: Set<Modifier>
    /// macOS virtual key code, which names a position on the keyboard.
    public let keyCode: UInt16

    /// Reads text like "cmd+shift+4". Returns nil unless it has exactly one known key.
    public init?(_ text: String) {
        var modifiers: Set<Modifier> = []
        var keyCode: UInt16?
        for part in text.lowercased().split(separator: "+", omittingEmptySubsequences: false) {
            let name = part.filter { !$0.isWhitespace }
            if let modifier = Self.modifierNames[name] {
                modifiers.insert(modifier)
            } else if let code = Self.keyCodes[name], keyCode == nil {
                keyCode = code
            } else {
                return nil
            }
        }
        guard let keyCode else { return nil }
        self.modifiers = modifiers
        self.keyCode = keyCode
    }

    private static let modifierNames: [String: Modifier] = [
        "cmd": .command, "command": .command, "shift": .shift,
        "opt": .option, "option": .option, "alt": .option,
        "ctrl": .control, "control": .control,
    ]

    private static let keyCodes: [String: UInt16] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11,
        "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "o": 31, "u": 32, "i": 34, "p": 35,
        "l": 37, "j": 38, "k": 40, "n": 45, "m": 46,
        "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "9": 25, "7": 26, "8": 28, "0": 29,
        "=": 24, "-": 27, "]": 30, "[": 33, "'": 39, ";": 41, "\\": 42, ",": 43, "/": 44, ".": 47, "`": 50,
        "return": 36, "enter": 36, "tab": 48, "space": 49, "delete": 51, "esc": 53, "escape": 53,
        "left": 123, "right": 124, "down": 125, "up": 126,
        "home": 115, "pageup": 116, "end": 119, "pagedown": 121,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100,
        "f9": 101, "f10": 109, "f11": 103, "f12": 111,
    ]
}
