import AppKit

final class LibraryController: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    var onReveal: ((ShelfItem.ID) -> Void)?
    var onManageClassification: (() -> Void)?

    private let store: ShelfStore
    private let window: NSWindow
    private let tableView = NSTableView()
    private let searchField = NSSearchField()
    private let groupPopup = NSPopUpButton()
    private let tagPopup = NSPopUpButton()
    private let statusPopup = NSPopUpButton()
    private let countLabel = NSTextField(labelWithString: "")
    private let openButton = NSButton(title: "打开 / 定位", target: nil, action: nil)
    private let metadataButton = NSButton(title: "编辑分类…", target: nil, action: nil)
    private let archiveButton = NSButton(title: "归档", target: nil, action: nil)
    private let deleteButton = NSButton(title: "彻底删除", target: nil, action: nil)
    private var filteredItems: [ShelfItem] = []

    init(store: ShelfStore) {
        self.store = store
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 860, height: 520),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "Shelfline 内容库"
        window.minSize = NSSize(width: 720, height: 420)
        window.isReleasedWhenClosed = false
        configureContent()
        reload()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reload),
            name: .shelflineStoreDidChange,
            object: nil
        )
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

    func showTrash() {
        statusPopup.selectItem(at: 3)
        show()
    }

    func savePreview(to url: URL) {
        guard let view = window.contentView else { return }
        let rect = view.bounds
        guard let representation = view.bitmapImageRepForCachingDisplay(in: rect) else { return }
        view.cacheDisplay(in: rect, to: representation)
        guard let data = representation.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: url)
    }

    private func configureContent() {
        guard let content = window.contentView else { return }
        searchField.frame = NSRect(x: 16, y: 476, width: 280, height: 28)
        searchField.autoresizingMask = [.maxXMargin, .minYMargin]
        searchField.placeholderString = "搜索标题、正文、路径、分组或标签"
        searchField.target = self
        searchField.action = #selector(reload)
        searchField.delegate = self
        content.addSubview(searchField)

        configurePopup(groupPopup, frame: NSRect(x: 308, y: 476, width: 140, height: 28))
        configurePopup(tagPopup, frame: NSRect(x: 456, y: 476, width: 140, height: 28))
        configurePopup(statusPopup, frame: NSRect(x: 604, y: 476, width: 140, height: 28))
        content.addSubview(groupPopup)
        content.addSubview(tagPopup)
        content.addSubview(statusPopup)
        statusPopup.addItems(withTitles: ["全部状态", "挂绳上", "已归档", "回收站"])
        statusPopup.selectItem(at: 0)

        countLabel.frame = NSRect(x: 754, y: 480, width: 90, height: 20)
        countLabel.autoresizingMask = [.minXMargin, .minYMargin]
        countLabel.textColor = .secondaryLabelColor
        countLabel.alignment = .right
        content.addSubview(countLabel)

        let scroll = NSScrollView(frame: NSRect(x: 16, y: 64, width: 828, height: 398))
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        for (identifier, title, width) in [
            ("title", "名称", 240),
            ("kind", "类型", 90),
            ("group", "分组", 120),
            ("tags", "标签", 260),
            ("status", "状态", 100)
        ] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(identifier))
            column.title = title
            column.width = CGFloat(width)
            tableView.addTableColumn(column)
        }
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(openSelected)
        tableView.usesAlternatingRowBackgroundColors = true
        scroll.documentView = tableView
        content.addSubview(scroll)

        openButton.frame = NSRect(x: 16, y: 16, width: 110, height: 30)
        openButton.autoresizingMask = [.maxXMargin, .maxYMargin]
        openButton.target = self
        openButton.action = #selector(openSelected)
        content.addSubview(openButton)

        metadataButton.frame = NSRect(x: 136, y: 16, width: 110, height: 30)
        metadataButton.autoresizingMask = [.maxXMargin, .maxYMargin]
        metadataButton.target = self
        metadataButton.action = #selector(editMetadata)
        content.addSubview(metadataButton)

        archiveButton.frame = NSRect(x: 256, y: 16, width: 110, height: 30)
        archiveButton.autoresizingMask = [.maxXMargin, .maxYMargin]
        archiveButton.target = self
        archiveButton.action = #selector(toggleArchive)
        content.addSubview(archiveButton)

        deleteButton.frame = NSRect(x: 376, y: 16, width: 110, height: 30)
        deleteButton.autoresizingMask = [.maxXMargin, .maxYMargin]
        deleteButton.target = self
        deleteButton.action = #selector(deletePermanently)
        content.addSubview(deleteButton)

        let manage = NSButton(title: "管理分类…", target: self, action: #selector(manageClassification))
        manage.frame = NSRect(x: 496, y: 16, width: 110, height: 30)
        manage.autoresizingMask = [.maxXMargin, .maxYMargin]
        content.addSubview(manage)
    }

    private func configurePopup(_ popup: NSPopUpButton, frame: NSRect) {
        popup.frame = frame
        popup.autoresizingMask = [.maxXMargin, .minYMargin]
        popup.target = self
        popup.action = #selector(reload)
    }

    @objc private func reload() {
        let selectedGroup = groupPopup.selectedItem?.representedObject as? String
        let selectedTag = tagPopup.selectedItem?.representedObject as? String
        reloadPopup(groupPopup, title: "全部分组", values: store.availableGroups, selected: selectedGroup, includesEmpty: true)
        reloadPopup(tagPopup, title: "全部标签", values: store.availableTags, selected: selectedTag, includesEmpty: false)
        let query = searchField.stringValue
        let group = groupPopup.selectedItem?.representedObject as? String
        let tag = tagPopup.selectedItem?.representedObject as? String
        if statusPopup.indexOfSelectedItem == 3 {
            filteredItems = store.searchDeleted(query: query, group: group, tag: tag)
        } else {
            filteredItems = store.searchLibrary(query: query, group: group, tag: tag).filter {
                switch statusPopup.indexOfSelectedItem {
                case 1: return !$0.archived
                case 2: return $0.archived
                default: return true
                }
            }
        }
        countLabel.stringValue = "\(filteredItems.count) 项"
        tableView.reloadData()
        updateArchiveButton()
    }

    private func reloadPopup(
        _ popup: NSPopUpButton,
        title: String,
        values: [String],
        selected: String?,
        includesEmpty: Bool
    ) {
        popup.removeAllItems()
        popup.addItem(withTitle: title)
        if includesEmpty {
            popup.addItem(withTitle: "未分组")
            popup.lastItem?.representedObject = ""
        }
        for value in values {
            popup.addItem(withTitle: value)
            popup.lastItem?.representedObject = value
        }
        if let selected, let index = popup.itemArray.firstIndex(where: { ($0.representedObject as? String) == selected }) {
            popup.selectItem(at: index)
        } else {
            popup.selectItem(at: 0)
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        reload()
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        filteredItems.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard filteredItems.indices.contains(row), let tableColumn else { return nil }
        let item = filteredItems[row]
        let identifier = tableColumn.identifier
        let textField: NSTextField
        if let existing = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTextField {
            textField = existing
        } else {
            textField = NSTextField(labelWithString: "")
            textField.identifier = identifier
            textField.lineBreakMode = .byTruncatingMiddle
        }
        switch identifier.rawValue {
        case "title": textField.stringValue = item.title
        case "kind": textField.stringValue = kindName(item.kind)
        case "group": textField.stringValue = item.group ?? "未分组"
        case "tags": textField.stringValue = item.tagList.joined(separator: "、")
        case "status": textField.stringValue = store.isDeleted(id: item.id) ? "回收站" : (item.archived ? "已归档" : "挂绳上")
        default: textField.stringValue = ""
        }
        return textField
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateArchiveButton()
    }

    private func selectedItem() -> ShelfItem? {
        let row = tableView.selectedRow
        guard filteredItems.indices.contains(row) else { return nil }
        return filteredItems[row]
    }

    private func updateArchiveButton() {
        guard let item = selectedItem() else {
            openButton.isEnabled = false
            metadataButton.isEnabled = false
            archiveButton.isEnabled = false
            deleteButton.isEnabled = false
            return
        }
        let deleted = store.isDeleted(id: item.id)
        openButton.isEnabled = true
        openButton.title = deleted ? "恢复并定位" : "打开 / 定位"
        metadataButton.isEnabled = !deleted
        archiveButton.isEnabled = true
        archiveButton.title = deleted ? "恢复" : (item.archived ? "挂回" : "归档")
        deleteButton.isEnabled = deleted
    }

    @objc private func openSelected() {
        guard let item = selectedItem() else { return }
        if store.isDeleted(id: item.id) {
            store.restoreDeleted(id: item.id)
        } else {
            if let url = item.url { NSWorkspace.shared.open(url) }
            if item.archived { store.restore(id: item.id) }
        }
        onReveal?(item.id)
    }

    @objc private func manageClassification() {
        onManageClassification?()
    }

    @objc private func editMetadata() {
        guard let item = selectedItem(), !store.isDeleted(id: item.id) else { return }
        CardMetadataEditor.show(for: item, store: store)
    }

    @objc private func toggleArchive() {
        guard let item = selectedItem() else { return }
        if store.isDeleted(id: item.id) {
            store.restoreDeleted(id: item.id)
        } else {
            item.archived ? store.restore(id: item.id) : store.archive(id: item.id)
        }
    }

    @objc private func deletePermanently() {
        guard let item = selectedItem(), store.isDeleted(id: item.id) else { return }
        let alert = NSAlert()
        alert.messageText = "彻底删除“\(item.title)”？"
        alert.informativeText = "此操作无法撤销。"
        alert.alertStyle = .critical
        alert.addButton(withTitle: "彻底删除")
        alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        store.deletePermanently(id: item.id)
    }

    private func kindName(_ kind: ShelfItemKind) -> String {
        switch kind {
        case .file: return "文件"
        case .folder: return "文件夹"
        case .note: return "便签"
        case .image: return "图片"
        case .application: return "应用"
        case .recentFiles: return "最近文件"
        case .todo: return "待办"
        case .link: return "链接"
        }
    }
}
