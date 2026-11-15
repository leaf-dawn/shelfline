import AppKit

final class QuickCaptureController: NSObject, NSTextFieldDelegate {
    enum CaptureKind: Int, CaseIterable {
        case note
        case todo
        case file
        case link

        var title: String {
            switch self {
            case .note: return "便签"
            case .todo: return "待办"
            case .file: return "文件"
            case .link: return "链接"
            }
        }

        var symbolName: String {
            switch self {
            case .note: return "note.text"
            case .todo: return "checklist"
            case .file: return "doc"
            case .link: return "link"
            }
        }

        var placeholder: String {
            switch self {
            case .note: return "记点什么，回车挂到绳子上…"
            case .todo: return "要做的事，回车加入待办…"
            case .file: return "输入文件路径或拖入文件…"
            case .link: return "粘贴网页链接，回车挂到绳子上…"
            }
        }
    }

    var onCreated: ((ShelfItem) -> Void)?

    private let store: ShelfStore
    private let panel: KeyablePanel
    private let field = NSTextField()
    private let kindControl = NSSegmentedControl()
    private let statusLabel = NSTextField(labelWithString: "")
    private var kind: CaptureKind = .note
    private var statusResetWork: DispatchWorkItem?

    private static let panelSize = NSSize(width: 620, height: 118)

    init(store: ShelfStore) {
        self.store = store
        panel = KeyablePanel(
            contentRect: NSRect(origin: .zero, size: Self.panelSize),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        super.init()
        configurePanel()
        configureContent()
    }

    var isVisible: Bool { panel.isVisible }

    func show(on screen: NSScreen? = nil) {
        guard let target = screen ?? NSScreen.main else { return }
        kindControl.selectedSegment = kind.rawValue
        field.placeholderString = kind.placeholder
        let visible = target.visibleFrame
        panel.setFrameOrigin(NSPoint(
            x: visible.midX - Self.panelSize.width / 2,
            y: visible.maxY - Self.panelSize.height - 96
        ))
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
        showStatus(defaultHint, isError: false)
        NSLog("Shelfline quick capture shown")
    }

    func hide() {
        field.stringValue = ""
        panel.orderOut(nil)
    }

    func toggle() {
        isVisible ? hide() : show()
    }

    func show(kind: CaptureKind, on screen: NSScreen? = nil) {
        self.kind = kind
        show(on: screen)
    }

    // MARK: - Capture

    @discardableResult
    func capture(text: String, kind: CaptureKind) -> ShelfItem? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        switch kind {
        case .note:
            if let url = Self.webURL(from: trimmed) {
                return store.addLink(url: url)
            }
            return store.addNote(text: trimmed)
        case .todo:
            if let existing = store.sortedItems.last(where: { $0.kind == .todo }),
               var todos = existing.todos {
                todos.append(TodoItem(text: trimmed))
                store.updateTodos(id: existing.id, todos: todos)
                return store.item(id: existing.id)
            }
            return store.addTodo(todos: [TodoItem(text: trimmed)])
        case .file:
            guard let url = Self.resolvedLocalURL(from: trimmed) else { return nil }
            store.addFile(url: url, kind: Self.kind(for: url), origin: .manual)
            return store.items.first { $0.path == url.path }
        case .link:
            guard let url = Self.webURL(from: trimmed) else { return nil }
            return store.addLink(url: url)
        }
    }

    static func webURL(from text: String) -> URL? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.contains("\n") else { return nil }
        if !value.contains("://") {
            guard value.lowercased().hasPrefix("www.") else { return nil }
            value = "https://\(value)"
        }
        guard let url = URL(string: value),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              host.contains(".") else { return nil }
        return url
    }

    static func resolvedLocalURL(from text: String) -> URL? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if value.hasPrefix("file://"), let url = URL(string: value) {
            value = url.path
        }
        if value.hasPrefix("~") {
            value = (value as NSString).expandingTildeInPath
        }
        guard value.hasPrefix("/") else { return nil }
        let url = URL(fileURLWithPath: value)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    static func kind(for url: URL) -> ShelfItemKind {
        if url.pathExtension.lowercased() == "app" { return .application }
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
        if values?.isDirectory == true { return .folder }
        return .file
    }

    // MARK: - UI

    private var defaultHint: String {
        "回车添加 · Tab 切换类型 · Esc 关闭"
    }

    private func configurePanel() {
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isReleasedWhenClosed = false
    }

    private func configureContent() {
        let background = NSVisualEffectView(frame: NSRect(origin: .zero, size: Self.panelSize))
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = DesignTokens.Radius.panel
        background.layer?.cornerCurve = .continuous
        background.layer?.masksToBounds = true

        let icon = NSImageView(frame: NSRect(x: 20, y: 71, width: 22, height: 22))
        icon.image = NSImage(systemSymbolName: "link.badge.plus", accessibilityDescription: "快速捕获")
        icon.contentTintColor = .secondaryLabelColor
        background.addSubview(icon)

        field.frame = NSRect(x: 52, y: 66, width: Self.panelSize.width - 76, height: 32)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = DesignTokens.Typography.editorBody
        field.placeholderString = CaptureKind.note.placeholder
        field.delegate = self
        background.addSubview(field)

        kindControl.segmentCount = CaptureKind.allCases.count
        for item in CaptureKind.allCases {
            kindControl.setLabel(item.title, forSegment: item.rawValue)
            kindControl.setWidth(66, forSegment: item.rawValue)
        }
        kindControl.frame = NSRect(x: 16, y: 20, width: 270, height: 26)
        kindControl.segmentStyle = .rounded
        kindControl.selectedSegment = CaptureKind.note.rawValue
        kindControl.target = self
        kindControl.action = #selector(kindChanged)
        background.addSubview(kindControl)

        statusLabel.frame = NSRect(x: 272, y: 24, width: Self.panelSize.width - 292, height: 18)
        statusLabel.font = DesignTokens.Typography.cardMeta
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.alignment = .right
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.stringValue = defaultHint
        background.addSubview(statusLabel)

        panel.contentView = background
    }

    @objc private func kindChanged() {
        guard let selected = CaptureKind(rawValue: kindControl.selectedSegment) else { return }
        kind = selected
        field.placeholderString = selected.placeholder
        showStatus(defaultHint, isError: false)
        panel.makeFirstResponder(field)
    }

    private func submit() {
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            NSSound.beep()
            return
        }
        if kind == .file, Self.resolvedLocalURL(from: text) == nil {
            showStatus("找不到这个路径，试试拖入文件或输入绝对路径", isError: true)
            NSSound.beep()
            return
        }
        if kind == .link, Self.webURL(from: text) == nil {
            showStatus("这不像一个网址，试试粘贴完整链接 https://…", isError: true)
            NSSound.beep()
            return
        }
        guard let item = capture(text: text, kind: kind) else {
            showStatus("没有添加成功，再试一次", isError: true)
            return
        }
        onCreated?(item)
        field.stringValue = ""
        showStatus(confirmation(for: item), isError: false)
    }

    private func confirmation(for item: ShelfItem) -> String {
        switch item.kind {
        case .note: return "已添加便签 · 继续输入"
        case .todo: return "已加入待办 · 继续输入"
        case .folder: return "已挂上文件夹 · 继续输入"
        case .application: return "已挂上应用 · 继续输入"
        case .link: return "已挂上链接 · 继续输入"
        default: return "已挂上文件 · 继续输入"
        }
    }

    private func showStatus(_ text: String, isError: Bool) {
        statusResetWork?.cancel()
        statusLabel.stringValue = text
        statusLabel.textColor = isError
            ? NSColor.systemRed.withAlphaComponent(0.85)
            : .secondaryLabelColor
        guard !isError, text != defaultHint else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.statusLabel.stringValue = self?.defaultHint ?? ""
            self?.statusLabel.textColor = .secondaryLabelColor
        }
        statusResetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: work)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.insertNewline(_:)):
            submit()
            return true
        case #selector(NSResponder.insertTab(_:)):
            cycleKind(by: 1)
            return true
        case #selector(NSResponder.insertBacktab(_:)):
            cycleKind(by: -1)
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            hide()
            return true
        default:
            return false
        }
    }

    private func cycleKind(by offset: Int) {
        let count = CaptureKind.allCases.count
        let next = (kind.rawValue + offset + count) % count
        kindControl.selectedSegment = next
        kindChanged()
    }

    func controlTextDidChange(_ obj: Notification) {
        guard kind == .note,
              let url = Self.resolvedLocalURL(from: field.stringValue),
              url.hasDirectoryPath || url.pathExtension.lowercased() == "app" else { return }
        showStatus("这是一个\(Self.kind(for: url) == .application ? "应用" : "文件夹")，按 Tab 切换为文件", isError: false)
    }
}
