import AppKit

enum ShelfTheme: String, CaseIterable {
    case system
    case light
    case dark
    case ocean
    case forest

    var displayName: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        case .ocean: return "海洋"
        case .forest: return "森林"
        }
    }
}

final class AppearanceController {
    static let shared = AppearanceController()

    private let defaults: UserDefaults
    private let key = "shelfline.theme"
    private(set) var theme: ShelfTheme

    init(userDefaults: UserDefaults = .standard) {
        defaults = userDefaults
        theme = ShelfTheme(rawValue: userDefaults.string(forKey: key) ?? "") ?? .system
    }

    var titleColor: NSColor {
        isDark ? NSColor(calibratedWhite: 0.94, alpha: 1) : NSColor(calibratedWhite: 0.12, alpha: 1)
    }

    var ropeColor: NSColor {
        switch theme {
        case .ocean: return NSColor(calibratedRed: 0.16, green: 0.36, blue: 0.48, alpha: 1)
        case .forest: return NSColor(calibratedRed: 0.20, green: 0.34, blue: 0.19, alpha: 1)
        default: return NSColor(calibratedRed: 0.29, green: 0.19, blue: 0.12, alpha: 1)
        }
    }

    private var isDark: Bool {
        switch theme {
        case .dark, .ocean, .forest: return true
        case .light: return false
        case .system:
            return NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
    }

    func apply() {
        switch theme {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark, .ocean, .forest: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    func setTheme(_ theme: ShelfTheme) {
        self.theme = theme
        defaults.set(theme.rawValue, forKey: key)
        apply()
        NotificationCenter.default.post(name: .shelflineAppearanceDidChange, object: nil)
    }

    func previewTheme(_ theme: ShelfTheme) {
        self.theme = theme
        apply()
        NotificationCenter.default.post(name: .shelflineAppearanceDidChange, object: nil)
    }

    func cardColor(for kind: ShelfItemKind) -> NSColor {
        guard !isDark else {
            switch kind {
            case .note: return NSColor(calibratedRed: 0.31, green: 0.28, blue: 0.17, alpha: 1)
            case .image, .recentFiles: return NSColor(calibratedRed: 0.16, green: 0.25, blue: 0.31, alpha: 1)
            case .folder: return NSColor(calibratedRed: 0.18, green: 0.23, blue: 0.29, alpha: 1)
            case .application: return NSColor(calibratedRed: 0.25, green: 0.20, blue: 0.31, alpha: 1)
            case .todo: return NSColor(calibratedRed: 0.16, green: 0.29, blue: 0.20, alpha: 1)
            case .link: return NSColor(calibratedRed: 0.19, green: 0.22, blue: 0.33, alpha: 1)
            case .file: return NSColor(calibratedWhite: 0.20, alpha: 1)
            }
        }
        if theme == .ocean {
            return NSColor(calibratedRed: 0.87, green: 0.95, blue: 0.98, alpha: 1)
        }
        if theme == .forest {
            return NSColor(calibratedRed: 0.90, green: 0.96, blue: 0.88, alpha: 1)
        }
        switch kind {
        case .note: return NSColor(calibratedRed: 1.0, green: 0.95, blue: 0.73, alpha: 1)
        case .image: return NSColor(calibratedRed: 0.91, green: 0.95, blue: 0.99, alpha: 1)
        case .folder: return NSColor(calibratedRed: 0.93, green: 0.95, blue: 0.99, alpha: 1)
        case .file: return NSColor(calibratedWhite: 0.985, alpha: 1)
        case .application: return NSColor(calibratedRed: 0.95, green: 0.93, blue: 0.99, alpha: 1)
        case .recentFiles: return NSColor(calibratedRed: 0.90, green: 0.96, blue: 0.99, alpha: 1)
        case .todo: return NSColor(calibratedRed: 0.91, green: 0.98, blue: 0.91, alpha: 1)
        case .link: return NSColor(calibratedRed: 0.90, green: 0.93, blue: 1.0, alpha: 1)
        }
    }

    func bodyTextColor(for kind: ShelfItemKind) -> NSColor {
        if isDark {
            switch kind {
            case .note: return NSColor(calibratedRed: 0.93, green: 0.88, blue: 0.65, alpha: 1)
            case .link: return NSColor(calibratedRed: 0.80, green: 0.85, blue: 1.0, alpha: 1)
            default: return NSColor(calibratedRed: 0.80, green: 0.88, blue: 0.82, alpha: 1)
            }
        }
        switch kind {
        case .todo: return NSColor(calibratedRed: 0.16, green: 0.31, blue: 0.20, alpha: 1)
        case .link: return NSColor(calibratedRed: 0.21, green: 0.25, blue: 0.43, alpha: 1)
        default: return NSColor(calibratedRed: 0.25, green: 0.22, blue: 0.15, alpha: 1)
        }
    }
}
