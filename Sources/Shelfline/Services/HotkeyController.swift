import AppKit

enum HotkeyAction: String, CaseIterable {
    case quickCapture
    case toggleLine
    case newNote
    case pasteNote
    case library

    var displayName: String {
        switch self {
        case .quickCapture: return "快速捕获"
        case .toggleLine: return "显示 / 隐藏晾衣绳"
        case .newNote: return "新建便签"
        case .pasteNote: return "粘贴为便签"
        case .library: return "打开内容库"
        }
    }
}

struct HotkeyBinding: Codable, Equatable {
    var keyCode: Int
    var modifiers: Int
}

struct HotkeyOption {
    let title: String
    let value: Int
}

final class HotkeyController {
    static let keyOptions = [
        HotkeyOption(title: "A", value: 0), HotkeyOption(title: "B", value: 11),
        HotkeyOption(title: "C", value: 8), HotkeyOption(title: "D", value: 2),
        HotkeyOption(title: "E", value: 14), HotkeyOption(title: "F", value: 3),
        HotkeyOption(title: "G", value: 5), HotkeyOption(title: "H", value: 4),
        HotkeyOption(title: "I", value: 34), HotkeyOption(title: "J", value: 38),
        HotkeyOption(title: "K", value: 40), HotkeyOption(title: "L", value: 37),
        HotkeyOption(title: "N", value: 45), HotkeyOption(title: "O", value: 31),
        HotkeyOption(title: "P", value: 35), HotkeyOption(title: "Q", value: 12),
        HotkeyOption(title: "R", value: 15), HotkeyOption(title: "T", value: 17),
        HotkeyOption(title: "V", value: 9), HotkeyOption(title: "W", value: 13),
        HotkeyOption(title: "空格", value: 49)
    ]
    var onAction: ((HotkeyAction) -> Void)?

    private let defaults: UserDefaults
    private let storageKey = "shelfline.hotkeys"
    private var bindings: [HotkeyAction: HotkeyBinding]
    private var globalMonitor: Any?
    private var localMonitor: Any?

    init(userDefaults: UserDefaults = .standard) {
        defaults = userDefaults
        var loaded: [HotkeyAction: HotkeyBinding] = [:]
        if let data = userDefaults.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode([String: HotkeyBinding].self, from: data) {
            for (key, value) in saved {
                if let action = HotkeyAction(rawValue: key) { loaded[action] = value }
            }
        }
        bindings = [
            .quickCapture: HotkeyBinding(keyCode: 49, modifiers: Self.quickCaptureModifiers),
            .toggleLine: HotkeyBinding(keyCode: 17, modifiers: Self.defaultModifiers),
            .newNote: HotkeyBinding(keyCode: 45, modifiers: Self.defaultModifiers),
            .pasteNote: HotkeyBinding(keyCode: 9, modifiers: Self.defaultModifiers),
            .library: HotkeyBinding(keyCode: 37, modifiers: Self.defaultModifiers)
        ]
        loaded.forEach { bindings[$0.key] = $0.value }
    }

    deinit {
        stop()
    }

    static var defaultModifiers: Int {
        Int(NSEvent.ModifierFlags([.control, .option]).rawValue)
    }

    static var quickCaptureModifiers: Int {
        Int(NSEvent.ModifierFlags([.command, .option]).rawValue)
    }

    static var modifierOptions: [HotkeyOption] {
        [
            HotkeyOption(title: "Control + Option", value: defaultModifiers),
            HotkeyOption(title: "Command + Option", value: Int(NSEvent.ModifierFlags([.command, .option]).rawValue)),
            HotkeyOption(title: "Control + Command", value: Int(NSEvent.ModifierFlags([.control, .command]).rawValue)),
            HotkeyOption(title: "Command + Shift", value: Int(NSEvent.ModifierFlags([.command, .shift]).rawValue)),
            HotkeyOption(title: "Control + Shift", value: Int(NSEvent.ModifierFlags([.control, .shift]).rawValue))
        ]
    }

    func binding(for action: HotkeyAction) -> HotkeyBinding {
        bindings[action] ?? HotkeyBinding(keyCode: 0, modifiers: Self.defaultModifiers)
    }

    func update(action: HotkeyAction, keyCode: Int, modifiers: Int) {
        bindings[action] = HotkeyBinding(keyCode: keyCode, modifiers: modifiers)
        let saved = Dictionary(uniqueKeysWithValues: bindings.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(saved) { defaults.set(data, forKey: storageKey) }
    }

    func start() {
        guard globalMonitor == nil, localMonitor == nil else { return }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            _ = self?.handle(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handle(event) == true ? nil : event
        }
    }

    func stop() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
    }

    private func handle(_ event: NSEvent) -> Bool {
        let modifiers = Int(event.modifierFlags.intersection([.control, .option, .command, .shift]).rawValue)
        for (action, binding) in bindings where binding.keyCode == Int(event.keyCode) && binding.modifiers == modifiers {
            onAction?(action)
            return true
        }
        return false
    }
}
