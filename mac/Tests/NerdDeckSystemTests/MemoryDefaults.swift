import Foundation

/// Settings that never reach the disk, so tests leave nothing in ~/Library/Preferences.
final class MemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]

    init() { super.init(suiteName: nil)! }

    override func object(forKey name: String) -> Any? { values[name] }
    override func data(forKey name: String) -> Data? { values[name] as? Data }
    override func float(forKey name: String) -> Float { (values[name] as? NSNumber)?.floatValue ?? 0 }
    override func set(_ value: Any?, forKey name: String) { values[name] = value }
    override func set(_ value: Float, forKey name: String) { values[name] = NSNumber(value: value) }
    override func removeObject(forKey name: String) { values[name] = nil }
}
