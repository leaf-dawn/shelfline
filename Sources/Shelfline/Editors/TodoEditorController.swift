import AppKit

final class TodoEditorController: NSObject, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate {
    let panel: NSPanel
    private let tableView = NSTableView()
    private var todos: [TodoItem]
    private let onSave: ([TodoItem]) -> Void

    init(todos: [TodoItem] = [], onSave: @escaping ([TodoItem]) -> Void) {
        self.todos = todos
        self.onSave = onSave
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 420),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        panel.title = "Shelfline 待办事项"
        panel.minSize = NSSize(width: 380, height: 300)
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.center()
        configureContent()
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        tableView.reloadData()
    }

    private func configureContent() {
        guard let content = panel.contentView else { return }
        let scroll = NSScrollView(frame: NSRect(x: 16, y: 58, width: 448, height: 346))
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("todo"))
        column.title = "任务"
        column.width = 440
        tableView.addTableColumn(column)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = 38
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.allowsMultipleSelection = false
        scroll.documentView = tableView
        content.addSubview(scroll)

        let add = NSButton(title: "添加任务", target: self, action: #selector(addTodo))
        add.frame = NSRect(x: 16, y: 14, width: 100, height: 30)
        add.autoresizingMask = [.maxXMargin, .maxYMargin]
        content.addSubview(add)

        let remove = NSButton(title: "删除选中", target: self, action: #selector(removeSelected))
        remove.frame = NSRect(x: 126, y: 14, width: 100, height: 30)
        remove.autoresizingMask = [.maxXMargin, .maxYMargin]
        content.addSubview(remove)

        let hint = NSTextField(labelWithString: "勾选或编辑后自动保存")
        hint.frame = NSRect(x: 278, y: 19, width: 186, height: 20)
        hint.autoresizingMask = [.minXMargin, .maxYMargin]
        hint.alignment = .right
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        content.addSubview(hint)
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        todos.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard todos.indices.contains(row) else { return nil }
        let todo = todos[row]
        let cell = TodoRowView(todo: todo)
        cell.onToggle = { [weak self] completed in
            guard let self, self.todos.indices.contains(row) else { return }
            self.todos[row].isCompleted = completed
            self.onSave(self.todos)
        }
        cell.onChange = { [weak self] text in
            guard let self, self.todos.indices.contains(row) else { return }
            self.todos[row].text = text
            self.onSave(self.todos)
        }
        return cell
    }

    @objc private func addTodo() {
        todos.append(TodoItem(text: ""))
        onSave(todos)
        tableView.reloadData()
        let row = todos.count - 1
        tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        tableView.scrollRowToVisible(row)
        DispatchQueue.main.async { [weak self] in
            guard let cell = self?.tableView.view(atColumn: 0, row: row, makeIfNecessary: true) as? TodoRowView else { return }
            self?.panel.makeFirstResponder(cell.textField)
        }
    }

    @objc private func removeSelected() {
        let row = tableView.selectedRow
        guard todos.indices.contains(row) else { return }
        todos.remove(at: row)
        onSave(todos)
        tableView.reloadData()
    }

    func windowWillClose(_ notification: Notification) {
        todos = todos.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        onSave(todos)
    }
}

private final class TodoRowView: NSView, NSTextFieldDelegate {
    let textField = NSTextField()
    var onToggle: ((Bool) -> Void)?
    var onChange: ((String) -> Void)?

    private let checkbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)

    init(todo: TodoItem) {
        super.init(frame: NSRect(x: 0, y: 0, width: 440, height: 38))
        checkbox.frame = NSRect(x: 8, y: 8, width: 22, height: 22)
        checkbox.state = todo.isCompleted ? .on : .off
        checkbox.target = self
        checkbox.action = #selector(toggle)
        addSubview(checkbox)

        textField.frame = NSRect(x: 36, y: 7, width: 394, height: 24)
        textField.stringValue = todo.text
        textField.placeholderString = "输入待办事项"
        textField.font = .systemFont(ofSize: 13)
        textField.isBordered = false
        textField.drawsBackground = false
        textField.delegate = self
        textField.lineBreakMode = .byTruncatingTail
        addSubview(textField)
        updateTextStyle(completed: todo.isCompleted)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func toggle() {
        let completed = checkbox.state == .on
        updateTextStyle(completed: completed)
        onToggle?(completed)
    }

    private func updateTextStyle(completed: Bool) {
        textField.textColor = completed ? .secondaryLabelColor : .labelColor
    }

    func controlTextDidChange(_ notification: Notification) {
        onChange?(textField.stringValue)
    }
}
