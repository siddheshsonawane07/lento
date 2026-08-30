import ScreenSaver
import AppKit

/// Colour schemes. Each is a dark base plus three aurora blob tints.
enum Palette: Int, CaseIterable {
    case midnight = 0, ember, forest, mono

    var title: String {
        switch self {
        case .midnight: return "Midnight"
        case .ember:    return "Ember"
        case .forest:   return "Forest"
        case .mono:     return "Mono"
        }
    }

    var base: NSColor {
        switch self {
        case .midnight: return NSColor(srgbRed: 0.020, green: 0.027, blue: 0.059, alpha: 1)
        case .ember:    return NSColor(srgbRed: 0.043, green: 0.024, blue: 0.016, alpha: 1)
        case .forest:   return NSColor(srgbRed: 0.016, green: 0.035, blue: 0.039, alpha: 1)
        case .mono:     return NSColor(srgbRed: 0.024, green: 0.024, blue: 0.027, alpha: 1)
        }
    }

    var blobs: [NSColor] {
        switch self {
        case .midnight: return [NSColor(srgbRed: 0.18, green: 0.36, blue: 1.00, alpha: 1),
                                NSColor(srgbRed: 0.48, green: 0.23, blue: 1.00, alpha: 1),
                                NSColor(srgbRed: 0.00, green: 0.76, blue: 0.66, alpha: 1)]
        case .ember:    return [NSColor(srgbRed: 1.00, green: 0.42, blue: 0.17, alpha: 1),
                                NSColor(srgbRed: 1.00, green: 0.18, blue: 0.44, alpha: 1),
                                NSColor(srgbRed: 1.00, green: 0.76, blue: 0.29, alpha: 1)]
        case .forest:   return [NSColor(srgbRed: 0.12, green: 0.75, blue: 0.56, alpha: 1),
                                NSColor(srgbRed: 0.18, green: 0.56, blue: 1.00, alpha: 1),
                                NSColor(srgbRed: 0.61, green: 0.88, blue: 0.36, alpha: 1)]
        case .mono:     return [NSColor(srgbRed: 0.85, green: 0.87, blue: 0.92, alpha: 1),
                                NSColor(srgbRed: 0.45, green: 0.48, blue: 0.55, alpha: 1),
                                NSColor(srgbRed: 0.62, green: 0.64, blue: 0.70, alpha: 1)]
        }
    }

    /// Text colour, tinted very slightly toward the scheme so it sits in the image.
    var ink: NSColor {
        switch self {
        case .midnight: return NSColor(srgbRed: 0.92, green: 0.94, blue: 1.00, alpha: 1)
        case .ember:    return NSColor(srgbRed: 1.00, green: 0.96, blue: 0.92, alpha: 1)
        case .forest:   return NSColor(srgbRed: 0.93, green: 1.00, blue: 0.97, alpha: 1)
        case .mono:     return NSColor(srgbRed: 0.96, green: 0.96, blue: 0.96, alpha: 1)
        }
    }
}

/// Backed by ScreenSaverDefaults so settings survive across launches and are
/// shared between the preview instance and the real one.
final class Prefs {
    static let moduleName = "com.siddhesh.Nocturne"

    private let store: UserDefaults

    init() {
        store = ScreenSaverDefaults(forModuleWithName: Prefs.moduleName) ?? .standard
        store.register(defaults: [
            "palette": Palette.midnight.rawValue,
            "use24Hour": false,
            "showSeconds": false,
            "showDate": true,
            "message": "",
            "starDensity": 1.0,
            "clockScale": 1.0,
        ])
    }

    var palette: Palette {
        get { Palette(rawValue: store.integer(forKey: "palette")) ?? .midnight }
        set { store.set(newValue.rawValue, forKey: "palette") }
    }
    var use24Hour: Bool {
        get { store.bool(forKey: "use24Hour") }
        set { store.set(newValue, forKey: "use24Hour") }
    }
    var showSeconds: Bool {
        get { store.bool(forKey: "showSeconds") }
        set { store.set(newValue, forKey: "showSeconds") }
    }
    var showDate: Bool {
        get { store.bool(forKey: "showDate") }
        set { store.set(newValue, forKey: "showDate") }
    }
    var message: String {
        get { store.string(forKey: "message") ?? "" }
        set { store.set(newValue, forKey: "message") }
    }
    /// 0 = no stars, 2 = twice the default field.
    var starDensity: Double {
        get { store.double(forKey: "starDensity") }
        set { store.set(newValue, forKey: "starDensity") }
    }
    /// Multiplier on the clock type size.
    var clockScale: Double {
        get { store.double(forKey: "clockScale") }
        set { store.set(newValue, forKey: "clockScale") }
    }

    func flush() { store.synchronize() }
}
