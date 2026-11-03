import AppKit
import XCTest
@testable import Shelfline

final class PreferencesTests: XCTestCase {
    func testThemeSelectionPersists() {
        let (defaults, suiteName) = makeDefaults()
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            NSApp.appearance = nil
        }

        AppearanceController(userDefaults: defaults).setTheme(.ocean)
        XCTAssertEqual(AppearanceController(userDefaults: defaults).theme, .ocean)
    }

    func testHotkeyBindingPersistsAcrossControllerInstances() {
        let (defaults, suiteName) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let modifiers = Int(NSEvent.ModifierFlags([.command, .option]).rawValue)

        let controller = HotkeyController(userDefaults: defaults)
        controller.update(action: .library, keyCode: 38, modifiers: modifiers)
        let reloaded = HotkeyController(userDefaults: defaults)
        XCTAssertEqual(reloaded.binding(for: .library), HotkeyBinding(keyCode: 38, modifiers: modifiers))
        XCTAssertEqual(reloaded.binding(for: .toggleLine).keyCode, 17)
    }

    private func makeDefaults() -> (UserDefaults, String) {
        let suiteName = "ShelflineTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (defaults, suiteName)
    }
}
