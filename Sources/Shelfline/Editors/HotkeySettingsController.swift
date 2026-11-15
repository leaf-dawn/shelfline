import AppKit

final class HotkeySettingsController: NSObject {
    private let controller: HotkeyController
    private let window: NSWindow
    private var keyPopups: [HotkeyAction: NSPopUpButton] = [:]
    private var modifierPopups: [HotkeyAction: NSPopUpButton] = [:]

    init(controller: HotkeyController) {
        self.controller = controller
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 380),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "Shelfline 快捷键"
        window.isReleasedWhenClosed = false
        configureContent()
    }

    func show() {
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func configureContent() {
        guard let content = window.contentView else { return }
        for (index, action) in HotkeyAction.allCases.enumerated() {
            let y = 304 - index * 54
            let label = NSTextField(labelWithString: action.displayName)
            label.frame = NSRect(x: 20, y: y + 5, width: 180, height: 24)
            content.addSubview(label)

            let keyPopup = NSPopUpButton(frame: NSRect(x: 210, y: y, width: 110, height: 30))
            configure(keyPopup, options: HotkeyController.keyOptions, action: action)
            content.addSubview(keyPopup)
            keyPopups[action] = keyPopup

            let modifierPopup = NSPopUpButton(frame: NSRect(x: 340, y: y, width: 230, height: 30))
            configure(modifierPopup, options: HotkeyController.modifierOptions, action: action)
            content.addSubview(modifierPopup)
            modifierPopups[action] = modifierPopup
        }

        let hint = NSTextField(labelWithString: "修改后立即生效，并自动保存。")
        hint.frame = NSRect(x: 20, y: 18, width: 400, height: 22)
        hint.textColor = .secondaryLabelColor
        content.addSubview(hint)
        reloadSelections()
    }

    private func configure(_ popup: NSPopUpButton, options: [HotkeyOption], action: HotkeyAction) {
        popup.identifier = NSUserInterfaceItemIdentifier(action.rawValue)
        popup.target = self
        popup.action = #selector(selectionChanged)
        for option in options {
            popup.addItem(withTitle: option.title)
            popup.lastItem?.representedObject = option.value
        }
    }

    private func reloadSelections() {
        for action in HotkeyAction.allCases {
            let binding = controller.binding(for: action)
            select(binding.keyCode, in: keyPopups[action])
            select(binding.modifiers, in: modifierPopups[action])
        }
    }

    private func select(_ value: Int, in popup: NSPopUpButton?) {
        guard let popup, let index = popup.itemArray.firstIndex(where: { ($0.representedObject as? Int) == value }) else { return }
        popup.selectItem(at: index)
    }

    @objc private func selectionChanged(_ sender: NSPopUpButton) {
        guard let rawValue = sender.identifier?.rawValue,
              let action = HotkeyAction(rawValue: rawValue),
              let selected = sender.selectedItem?.representedObject as? Int else { return }
        let current = controller.binding(for: action)
        if sender == keyPopups[action] {
            controller.update(action: action, keyCode: selected, modifiers: current.modifiers)
        } else {
            controller.update(action: action, keyCode: current.keyCode, modifiers: selected)
        }
    }
}
