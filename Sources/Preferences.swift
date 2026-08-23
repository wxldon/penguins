import Foundation

/// User-visible settings, backed by UserDefaults.
enum Prefs {
    private static let d = UserDefaults.standard

    enum Key {
        static let enabled = "enabled"
        static let idleSeconds = "idleSeconds"
        static let colonySize = "colonySize"
        static let penguinScale = "penguinScale"
    }

    static func registerDefaults() {
        d.register(defaults: [
            Key.enabled: true,
            Key.idleSeconds: 300.0,     // the 5 minutes this was built for
            Key.colonySize: 20,         // lively without swamping an older Mac
            Key.penguinScale: 1.1,      // small, so a hundred of them still read as individuals
        ])
    }

    static var enabled: Bool {
        get { d.bool(forKey: Key.enabled) }
        set { d.set(newValue, forKey: Key.enabled) }
    }

    static var idleSeconds: TimeInterval {
        get { d.double(forKey: Key.idleSeconds) }
        set { d.set(newValue, forKey: Key.idleSeconds) }
    }

    static var colonySize: Int {
        get { d.integer(forKey: Key.colonySize) }
        set { d.set(newValue, forKey: Key.colonySize) }
    }

    /// Points per XPenguins art pixel. The original 30px sprite filled ~2.9% of a
    /// 1024px screen; 1.6 reproduces that proportion on a Retina MacBook.
    static var penguinScale: Double {
        get { d.double(forKey: Key.penguinScale) }
        set { d.set(newValue, forKey: Key.penguinScale) }
    }
}
