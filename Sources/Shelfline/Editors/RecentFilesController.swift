import AppKit

final class RecentFilesController: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    var onRestore: (() -> Void)?

    private let store: ShelfStore
    private let window: NSWindow
    private let tableView = NSTableView()
    private let searchField = NSSearchField()
    private let restoreButton = NSButton(title: "挂到晾衣绳", target: nil, action: nil)
    private var filteredItems: [ShelfItem] = []
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()

    init(store: ShelfStore) {
        self.store = store
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 440),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "最近文件"
        window.minSize = NSSize(width: 620, height: 360)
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

    private func configureContent() {
        guard let content = window.contentView else { return }
        searchField.frame = NSRect(x: 16, y: 394, width: 320, height: 28)
        searchField.autoresizingMask = [.maxXMargin, .minYMargin]
        searchField.placeholderString = "搜索名称或路径"
        searchField.target = self
        searchField.action = #selector(reload)
        content.addSubview(searchField)

        let scroll = NSScrollView(frame: NSRect(x: 16, y: 58, width: 728, height: 322))
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder

        let nameColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name"))
        nameColumn.title = "名称"
        nameColumn.width = 220
        tableView.addTableColumn(nameColumn)
        let pathColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("path"))
        pathColumn.title = "位置"
        pathColumn.width = 330
        tableView.addTableColumn(pathColumn)
        let dateColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("date"))
        dateColumn.title = "日期"
        dateColumn.width = 150
        tableView.addTableColumn(dateColumn)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(restoreSelected)
        tableView.usesAlternatingRowBackgroundColors = true
        scroll.documentView = tableView
        content.addSubview(scroll)

        restoreButton.frame = NSRect(x: 16, y: 14, width: 124, height: 30)
        restoreButton.autoresizingMask = [.maxXMargin, .maxYMargin]
        restoreButton.target = self
        restoreButton.action = #selector(restoreSelected)
        content.addSubview(restoreButton)

        let finder = NSButton(title: "在 Finder 中显示", target: self, action: #selector(showInFinder))
        finder.frame = NSRect(x: 150, y: 14, width: 140, height: 30)
        finder.autoresizingMask = [.maxXMargin, .maxYMargin]
        content.addSubview(finder)

        let remove = NSButton(title: "移除记录", target: self, action: #selector(removeSelected))
        remove.frame = NSRect(x: 604, y: 14, width: 140, height: 30)
        remove.autoresizingMask = [.minXMargin, .maxYMargin]
        content.addSubview(remove)
    }

    @objc private func reload() {
        let query = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        filteredItems = store.sortedRecentFiles.filter {
            query.isEmpty || $0.title.lowercased().contains(query) || ($0.path?.lowercased().contains(query) ?? false)
        }
        tableView.reloadData()
    }

    private func selectedItem() -> ShelfItem? {
        let row = tableView.selectedRow
        guard filteredItems.indices.contains(row) else { return nil }
        return filteredItems[row]
    }

    @objc private func restoreSelected() {
        guard let item = selectedItem() else { return }
        store.restoreFile(id: item.id)
        onRestore?()
    }

    @objc private func showInFinder() {
        guard let url = selectedItem()?.url else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @objc private func removeSelected() {
        guard let item = selectedItem() else { return }
        store.removeRecentFile(id: item.id)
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
        case "name": textField.stringValue = item.title
        case "path": textField.stringValue = item.url?.deletingLastPathComponent().path ?? ""
        case "date": textField.stringValue = dateFormatter.string(from: item.createdAt)
        default: textField.stringValue = ""
        }
        return textField
    }
}
