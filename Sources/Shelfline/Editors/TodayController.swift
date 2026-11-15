import AppKit

final class TodayController: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    var onReveal: ((ShelfItem.ID) -> Void)?

    private enum Row {
        case header(String)
        case due(TodayDigest.DueEntry)
        case reminder(TodayDigest.ReminderEntry)
        case completion(TodayDigest.CompletionEntry)
    }

    private let store: ShelfStore
    private let window: NSWindow
    private let tableView = NSTableView()
    private let summaryLabel = NSTextField(labelWithString: "")
    private var rows: [Row] = []
    private var dueEntries: [TodayDigest.DueEntry] = []
    private var dueIndexForRow: [Int: Int] = [:]
    private let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    init(store: ShelfStore) {
        self.store = store
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "Shelfline 今日"
        window.minSize = NSSize(width: 720, height: 420)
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

        let heading = NSTextField(labelWithString: "今日")
        heading.font = .systemFont(ofSize: 24, weight: .semibold)
        heading.frame = NSRect(x: 20, y: 512, width: 160, height: 30)
        heading.autoresizingMask = [.maxXMargin, .minYMargin]
        content.addSubview(heading)

        let dateLabel = NSTextField(labelWithString: Self.dateText())
        dateLabel.font = .systemFont(ofSize: 12, weight: .medium)
        dateLabel.textColor = .secondaryLabelColor
        dateLabel.frame = NSRect(x: 90, y: 518, width: 260, height: 18)
        dateLabel.autoresizingMask = [.maxXMargin, .minYMargin]
        content.addSubview(dateLabel)

        summaryLabel.font = DesignTokens.Typography.cardMeta
        summaryLabel.textColor = .secondaryLabelColor
        summaryLabel.alignment = .right
        summaryLabel.frame = NSRect(x: 480, y: 520, width: 400, height: 18)
        summaryLabel.autoresizingMask = [.minXMargin, .minYMargin]
        content.addSubview(summaryLabel)

        let scroll = NSScrollView(frame: NSRect(x: 20, y: 58, width: 860, height: 440))
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = false

        for (identifier, title, width) in [("kind", "类型", 74), ("content", "内容", 590), ("time", "时间", 90), ("action", "操作", 90)] {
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
        tableView.rowHeight = 30
        tableView.intercellSpacing = NSSize(width: 8, height: 2)
        tableView.headerView = NSTableHeaderView()
        scroll.documentView = tableView
        content.addSubview(scroll)

        let hint = NSTextField(labelWithString: "双击任意一行可定位到绳子上的卡片；「今天到期」前的复选框可直接完成待办。")
        hint.font = DesignTokens.Typography.cardMeta
        hint.textColor = .secondaryLabelColor
        hint.frame = NSRect(x: 20, y: 24, width: 640, height: 18)
        hint.autoresizingMask = [.maxXMargin, .maxYMargin]
        content.addSubview(hint)

        let refresh = NSButton(title: "刷新", target: self, action: #selector(reload))
        refresh.frame = NSRect(x: 790, y: 18, width: 90, height: 28)
        refresh.autoresizingMask = [.minXMargin, .maxYMargin]
        content.addSubview(refresh)
    }

    private static func dateText(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 EEEE"
        return formatter.string(from: date)
    }

    @objc private func reload() {
        let digest = TodayDigest(items: store.items)
        rows = []
        dueEntries = digest.dueToday
        dueIndexForRow = [:]

        if !digest.dueToday.isEmpty {
            rows.append(.header("今天到期（\(digest.dueToday.count)）"))
            for (index, entry) in digest.dueToday.enumerated() {
                dueIndexForRow[rows.count] = index
                rows.append(.due(entry))
            }
        }
        if !digest.remindedToday.isEmpty {
            rows.append(.header("今天提醒（\(digest.remindedToday.count)）"))
            rows.append(contentsOf: digest.remindedToday.map(Row.reminder))
        }
        if !digest.recentlyCompleted.isEmpty {
            rows.append(.header("最近完成（\(digest.recentlyCompleted.count)）"))
            rows.append(contentsOf: digest.recentlyCompleted.map(Row.completion))
        }

        if rows.isEmpty {
            summaryLabel.stringValue = "今天没有到期、提醒或已完成的条目"
        } else {
            summaryLabel.stringValue = "到期 \(digest.dueToday.count) · 提醒 \(digest.remindedToday.count) · 完成 \(digest.recentlyCompleted.count)"
        }
        tableView.reloadData()
    }

    @objc private func openSelected() {
        guard rows.indices.contains(tableView.selectedRow) else { return }
        switch rows[tableView.selectedRow] {
        case .due(let entry): onReveal?(entry.itemID)
        case .reminder(let entry): onReveal?(entry.itemID)
        case .completion(let entry): onReveal?(entry.itemID)
        case .header: return
        }
    }

    @objc private func toggleDue(_ sender: NSButton) {
        guard dueEntries.indices.contains(sender.tag) else { return }
        let entry = dueEntries[sender.tag]
        guard var todos = store.items.first(where: { $0.id == entry.itemID })?.todos,
              let index = todos.firstIndex(where: { $0.id == entry.todoID }) else { return }
        todos[index].isCompleted = true
        store.updateTodos(id: entry.itemID, todos: todos)
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
        guard rows.indices.contains(row), case .header = rows[row] else { return false }
        return true
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        guard rows.indices.contains(row), case .header = rows[row] else { return true }
        return false
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard rows.indices.contains(row), let tableColumn else { return nil }
        if case .header(let title) = rows[row] {
            guard tableColumn.identifier.rawValue == "kind" else { return nil }
            let field = NSTextField(labelWithString: title)
            field.font = .systemFont(ofSize: 12, weight: .semibold)
            field.textColor = .secondaryLabelColor
            return field
        }

        let field = NSTextField(labelWithString: "")
        field.lineBreakMode = .byTruncatingTail
        field.font = .systemFont(ofSize: 12.5)

        switch (tableColumn.identifier.rawValue, rows[row]) {
        case ("kind", .due(let entry)):
            field.stringValue = kindName(entry.itemKind)
            field.textColor = .secondaryLabelColor
        case ("content", .due(let entry)):
            field.stringValue = entry.todoText
        case ("time", .due(let entry)):
            field.stringValue = timeFormatter.string(from: entry.dueDate)
            field.textColor = .secondaryLabelColor
        case ("action", .due):
            let button = NSButton(checkboxWithTitle: "", target: self, action: #selector(toggleDue(_:)))
            button.tag = dueIndexForRow[row] ?? 0
            button.toolTip = "标记为已完成"
            return button
        case ("kind", .reminder(let entry)):
            field.stringValue = kindName(entry.itemKind)
            field.textColor = .secondaryLabelColor
        case ("content", .reminder(let entry)):
            field.stringValue = entry.itemTitle
        case ("time", .reminder(let entry)):
            field.stringValue = timeFormatter.string(from: entry.reminderAt)
            field.textColor = .secondaryLabelColor
        case ("kind", .completion(let entry)):
            field.stringValue = kindName(entry.itemKind)
            field.textColor = .secondaryLabelColor
        case ("content", .completion(let entry)):
            field.stringValue = entry.itemTitle
        case ("time", .completion(let entry)):
            field.stringValue = "\(entry.completedCount)/\(entry.totalCount) 已完成"
            field.textColor = .secondaryLabelColor
        default:
            field.stringValue = ""
        }
        return field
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
