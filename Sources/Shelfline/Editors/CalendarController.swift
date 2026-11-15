import AppKit

final class CalendarController: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    var onReveal: ((ShelfItem.ID) -> Void)?

    private let store: ShelfStore
    private let window: NSWindow
    private let datePicker = NSDatePicker()
    private let searchField = NSSearchField()
    private let tableView = NSTableView()
    private let countLabel = NSTextField(labelWithString: "")
    private var items: [ShelfItem] = []
    private let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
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
        window.title = "Shelfline 日历历史"
        window.minSize = NSSize(width: 760, height: 460)
        window.isReleasedWhenClosed = false
        configureContent()
        reload()
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .shelflineStoreDidChange, object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func show(on date: Date = Date()) {
        datePicker.dateValue = date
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
        searchField.frame = NSRect(x: 16, y: 516, width: 360, height: 28)
        searchField.autoresizingMask = [.maxXMargin, .minYMargin]
        searchField.placeholderString = "在所选日期中搜索"
        searchField.target = self
        searchField.action = #selector(reload)
        searchField.delegate = self
        content.addSubview(searchField)

        for (title, action, x) in [("前一天", #selector(previousDay), 390), ("今天", #selector(today), 480), ("后一天", #selector(nextDay), 550)] {
            let button = NSButton(title: title, target: self, action: action)
            button.frame = NSRect(x: x, y: 515, width: 80, height: 30)
            button.autoresizingMask = [.maxXMargin, .minYMargin]
            content.addSubview(button)
        }
        countLabel.frame = NSRect(x: 690, y: 520, width: 194, height: 20)
        countLabel.autoresizingMask = [.minXMargin, .minYMargin]
        countLabel.alignment = .right
        content.addSubview(countLabel)

        datePicker.frame = NSRect(x: 16, y: 70, width: 230, height: 430)
        datePicker.autoresizingMask = [.maxXMargin, .minYMargin]
        datePicker.datePickerStyle = .clockAndCalendar
        datePicker.datePickerElements = [.yearMonthDay]
        datePicker.dateValue = Date()
        datePicker.target = self
        datePicker.action = #selector(reload)
        content.addSubview(datePicker)

        let scroll = NSScrollView(frame: NSRect(x: 260, y: 70, width: 624, height: 430))
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        for (identifier, title, width) in [("title", "名称", 250), ("kind", "类型", 90), ("time", "时间", 120), ("status", "状态", 100)] {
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

        let open = NSButton(title: "打开 / 定位", target: self, action: #selector(openSelected))
        open.frame = NSRect(x: 260, y: 20, width: 120, height: 30)
        open.autoresizingMask = [.maxXMargin, .maxYMargin]
        content.addSubview(open)
    }

    @objc private func reload() {
        items = store.searchHistory(on: datePicker.dateValue, query: searchField.stringValue)
        countLabel.stringValue = "\(items.count) 项"
        tableView.reloadData()
    }

    func controlTextDidChange(_ notification: Notification) {
        reload()
    }

    @objc private func previousDay() {
        datePicker.dateValue = Calendar.current.date(byAdding: .day, value: -1, to: datePicker.dateValue) ?? datePicker.dateValue
        reload()
    }

    @objc private func nextDay() {
        datePicker.dateValue = Calendar.current.date(byAdding: .day, value: 1, to: datePicker.dateValue) ?? datePicker.dateValue
        reload()
    }

    @objc private func today() {
        datePicker.dateValue = Date()
        reload()
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        items.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard items.indices.contains(row), let tableColumn else { return nil }
        let item = items[row]
        let identifier = tableColumn.identifier
        let field = NSTextField(labelWithString: "")
        field.lineBreakMode = .byTruncatingMiddle
        switch identifier.rawValue {
        case "title": field.stringValue = item.title
        case "kind": field.stringValue = kindName(item.kind)
        case "time": field.stringValue = timeFormatter.string(from: item.createdAt)
        case "status": field.stringValue = store.isDeleted(id: item.id) ? "回收站" : (item.archived ? "已归档" : "挂绳上")
        default: field.stringValue = ""
        }
        return field
    }

    @objc private func openSelected() {
        guard tableView.selectedRow >= 0, items.indices.contains(tableView.selectedRow) else { return }
        let item = items[tableView.selectedRow]
        if store.isDeleted(id: item.id) {
            store.restoreDeleted(id: item.id)
        } else if item.archived {
            store.restore(id: item.id)
        }
        onReveal?(item.id)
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
