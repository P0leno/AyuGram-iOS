import Foundation

public enum AyuGramIconSettings {
    private static let key = "swiftgram.ayuGram.iconSelection.v1"
    private static let lock = NSLock()
    private static var loaded = false
    private static var cached: String?

    public static var selectedName: String? {
        lock.lock()
        defer { lock.unlock() }
        if !loaded {
            cached = UserDefaults.standard.string(forKey: key)
            loaded = true
        }
        return cached
    }

    public static func select(_ name: String?) {
        let value = name ?? "AyuClassic"
        lock.lock()
        cached = value
        loaded = true
        lock.unlock()
        UserDefaults.standard.set(value, forKey: key)
    }
}
