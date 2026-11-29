import AppKit

/// Light, Dark or follow the system, numbered as the original numbers them (function 0x4045a0):
/// 0 = light, 1 = dark, 2 = system (the default when nothing is given).
enum AppearanceMode: Int, CaseIterable {
    case light = 0, dark = 1, system = 2

    var title: String {
        switch self {
        case .system: return "Use System Setting"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    private static let key = "appearance"

    /// The person's last choice from the View menu; the system setting until they pick one.
    static var current: AppearanceMode {
        get {
            let d = UserDefaults.standard
            guard d.object(forKey: key) != nil else { return .system }
            return AppearanceMode(rawValue: d.integer(forKey: key)) ?? .system
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
