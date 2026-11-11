import AppKit

final class ClassificationManagerController: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private enum Category: Int {
        case group
        case tag

        var title: String { self == .group ? "分组" : "标签" }
    }

    private let store: ShelfStore
    private let window: NSWindow
    private let categoryPopup = NSPopUpButton()
    private let tableView = NSTableView()
    private var category: Category = .group

    init(store: ShelfStore) {
        self.store = store
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 440),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "Shelfline 分类管理"
        window.isReleasedWhenClosed = false
        configureContent()
        reload()
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .shelflineStoreDidChange, object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func show() {
        reload()
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private var values: [String] {
        category == .group ? store.availableGroups : store.availableTags
    }

    private func configureContent() {
        guard let content = window.contentView else { return }
        categoryPopup.frame = NSRect(x: 16, y: 396, width: 160, height: 28)
        categoryPopup.autoresizingMask = [.maxXMargin, .minYMargin]
        categoryPopup.addItems(withTitles: ["分组", "标签"])
        categoryPopup.target = self
        categoryPopup.action = #selector(changeCategory)
        content.addSubview(categoryPopup)

        let scroll = NSScrollView(frame: NSRect(x: 16, y: 104, width: 488, height: 278))
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        let nameColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name"))
        nameColumn.title = "名称"
        nameColumn.width = 300
        tableView.addTableColumn(nameColumn)
        let countColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("count"))
        countColumn.title = "内容数"
        countColumn.width = 160
        tableView.addTableColumn(countColumn)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.usesAlternatingRowBackgroundColors = true
        scroll.documentView = tableView
        content.addSubview(scroll)

        for (title, action, x) in [
            ("新建", #selector(addCategory), 16),
            ("重命名", #selector(renameCategory), 106),
            ("移除并保留内容", #selector(removeCategory), 206),
            ("彻底删除", #selector(deleteCategory), 356)
        ] {
            let button = NSButton(title: title, target: self, action: action)
            button.frame = NSRect(x: x, y: 58, width: x == 206 ? 140 : 90, height: 30)
            button.autoresizingMask = [.maxXMargin, .maxYMargin]
            content.addSubview(button)
        }
        let hint = NSTextField(labelWithString: "彻底删除会将挂绳内容移入回收站，并永久清除回收站中的同类内容。")
        hint.frame = NSRect(x: 16, y: 20, width: 488, height: 24)
        hint.autoresizingMask = [.width, .maxYMargin]
        hint.textColor = .secondaryLabelColor
        content.addSubview(hint)
    }

    @objc private func changeCategory() {
        category = Category(rawValue: categoryPopup.indexOfSelectedItem) ?? .group
        reload()
    }

    @objc private func reload() {
        tableView.reloadData()
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        values.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard values.indices.contains(row), let tableColumn else { return nil }
        let name = values[row]
        let field = NSTextField(labelWithString: "")
        if tableColumn.identifier.rawValue == "name" {
            field.stringValue = name
        } else {
            let count = (store.items + store.deletedItems).filter {
                category == .group ? $0.group == name : $0.tagList.contains(name)
            }.count
            field.stringValue = "\(count)"
        }
        return field
    }

    private func selectedName() -> String? {
        guard values.indices.contains(tableView.selectedRow) else { return nil }
        return values[tableView.selectedRow]
    }

    @objc private func addCategory() {
        guard let name = prompt(title: "新建\(category.title)", value: "") else { return }
        category == .group ? store.createGroup(name) : store.createTag(name)
    }

    @objc private func renameCategory() {
        guard let oldName = selectedName(), let newName = prompt(title: "重命名\(category.title)", value: oldName) else { return }
        category == .group ? store.renameGroup(oldName, to: newName) : store.renameTag(oldName, to: newName)
    }

    @objc private func removeCategory() {
        guard let name = selectedName() else { return }
        let alert = NSAlert()
        alert.messageText = "移除\(category.title)“\(name)”？"
        alert.informativeText = "所有内容都会保留，仅移除此分类。"
        alert.addButton(withTitle: "移除")
        alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        category == .group ? store.deleteGroup(name, deleteContent: false) : store.deleteTag(name, deleteContent: false)
    }

    @objc private func deleteCategory() {
        guard let name = selectedName() else { return }
        let alert = NSAlert()
        alert.messageText = "彻底删除\(category.title)“\(name)”及关联内容？"
        alert.informativeText = "挂绳内容会进入回收站；回收站中的同类内容会永久删除。此操作无法撤销。"
        alert.alertStyle = .critical
        alert.addButton(withTitle: "彻底删除")
        alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        category == .group ? store.deleteGroup(name, deleteContent: true) : store.deleteTag(name, deleteContent: true)
    }

    private func prompt(title: String, value: String) -> String? {
        let alert = NSAlert()
        alert.messageText = title
        let field = NSTextField(string: value)
        field.frame = NSRect(x: 0, y: 0, width: 280, height: 26)
        alert.accessoryView = field
        alert.addButton(withTitle: "确定")
        alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let value = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
