import AppKit

enum CardMetadataEditor {
    static func show(for item: ShelfItem, store: ShelfStore) {
        let alert = NSAlert()
        alert.messageText = "编辑分类"
        alert.informativeText = "分组用于归类，多个标签用逗号分隔。"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")

        let groupField = NSTextField(string: item.group ?? "")
        groupField.placeholderString = "例如：工作"
        let tagsField = NSTextField(string: item.tagList.joined(separator: ", "))
        tagsField.placeholderString = "例如：重要, 周报"
        let stack = NSStackView(frame: NSRect(x: 0, y: 0, width: 340, height: 96))
        stack.orientation = .vertical
        stack.alignment = .left
        stack.spacing = 7
        stack.addArrangedSubview(NSTextField(labelWithString: "分组"))
        stack.addArrangedSubview(groupField)
        stack.addArrangedSubview(NSTextField(labelWithString: "标签"))
        stack.addArrangedSubview(tagsField)
        groupField.widthAnchor.constraint(equalToConstant: 340).isActive = true
        tagsField.widthAnchor.constraint(equalToConstant: 340).isActive = true
        alert.accessoryView = stack
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let tags = tagsField.stringValue.components(separatedBy: CharacterSet(charactersIn: ",，"))
        store.updateMetadata(id: item.id, group: groupField.stringValue, tags: tags)
    }
}
