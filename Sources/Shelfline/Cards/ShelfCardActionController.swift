import AppKit

final class ShelfCardActionController: NSObject {
    var onOpenRecentFiles: (() -> Void)?
    var onEditInlineNote: (() -> Void)?

    private let itemID: ShelfItem.ID
    private let store: ShelfStore
    private var todoEditor: TodoEditorController?

    init(itemID: ShelfItem.ID, store: ShelfStore) {
        self.itemID = itemID
        self.store = store
        super.init()
    }

    func menu(for item: ShelfItem) -> NSMenu {
        let menu = NSMenu()
        switch item.kind {
        case .note:
            addMenuItem(menu, title: "编辑便签", action: #selector(editNote))
            addMenuItem(menu, title: "复制文字", action: #selector(copyContent))
        case .todo:
            if (item.todos?.count ?? 0) > 3 {
                addMenuItem(menu, title: "查看全部待办…", action: #selector(editTodo))
            }
            addMenuItem(menu, title: "复制待办事项", action: #selector(copyContent))
        case .recentFiles:
            addMenuItem(menu, title: "查看最近文件", action: #selector(openRecentFiles))
            addMenuItem(menu, title: "复制最近文件列表", action: #selector(copyContent))
        case .link:
            addMenuItem(menu, title: "在浏览器打开", action: #selector(open))
            addMenuItem(menu, title: "复制链接", action: #selector(copyContent))
        case .application:
            addMenuItem(menu, title: "打开应用", action: #selector(open))
            addMenuItem(menu, title: "在 Finder 中显示", action: #selector(showInFinder))
            addMenuItem(menu, title: "复制应用", action: #selector(copyContent))
        default:
            addMenuItem(menu, title: "快速预览", action: #selector(preview))
            addMenuItem(menu, title: "打开", action: #selector(open))
            addMenuItem(menu, title: "在 Finder 中显示", action: #selector(showInFinder))
            addMenuItem(menu, title: "复制文件", action: #selector(copyContent))
        }
        if store.stackCount(for: itemID) > 1 {
            menu.addItem(.separator())
            addMenuItem(menu, title: "上一张", action: #selector(previousPage))
            addMenuItem(menu, title: "下一张", action: #selector(nextPage))
            addMenuItem(menu, title: "拆出当前卡片", action: #selector(splitFromStack))
        }
        menu.addItem(.separator())
        addMenuItem(menu, title: "编辑分类…", action: #selector(editMetadata))
        addMenuItem(menu, title: item.reminderAt == nil ? "设置提醒…" : "修改提醒…", action: #selector(setReminder))
        addMenuItem(menu, title: "归档", action: #selector(archive))
        menu.addItem(.separator())
        addMenuItem(menu, title: item.isPinned ? "取消固定" : "固定", action: #selector(togglePin))
        addMenuItem(menu, title: "从晾衣绳取下", action: #selector(remove))
        return menu
    }

    func pasteboardWriter(for item: ShelfItem) -> NSPasteboardWriting {
        if let url = item.url { return url as NSURL }
        return contentText(for: item) as NSString
    }

    @objc func preview() {
        guard let item = store.item(id: itemID), item.kind != .link, let url = item.url else { return }
        QuickLookPreview.shared.show(url)
    }

    @objc func open() {
        guard let url = store.item(id: itemID)?.url else { return }
        NSWorkspace.shared.open(url)
    }

    @objc func openRecentFiles() {
        onOpenRecentFiles?()
    }

    @objc func showInFinder() {
        guard let url = store.item(id: itemID)?.url else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @objc func copyContent() {
        guard let item = store.item(id: itemID) else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if item.kind == .link, let link = item.url?.absoluteString {
            pasteboard.setString(link, forType: .string)
        } else if let url = item.url {
            pasteboard.writeObjects([url as NSURL])
        } else {
            pasteboard.setString(contentText(for: item), forType: .string)
        }
    }

    @objc func editNote() {
        guard let item = store.item(id: itemID), item.kind == .note else { return }
        onEditInlineNote?()
    }

    @objc func editTodo() {
        guard let item = store.item(id: itemID), item.kind == .todo else { return }
        let editor = TodoEditorController(todos: item.todos ?? []) { [weak self] todos in
            self?.store.updateTodos(id: item.id, todos: todos)
        }
        todoEditor = editor
        editor.show()
    }

    @objc func previousPage() {
        store.cycleStack(id: itemID, forward: false)
    }

    @objc func nextPage() {
        store.cycleStack(id: itemID, forward: true)
    }

    @objc func splitFromStack() {
        store.splitItem(id: itemID)
    }

    @objc func editMetadata() {
        guard let item = store.item(id: itemID) else { return }
        CardMetadataEditor.show(for: item, store: store)
    }

    @objc func setReminder() {
        guard let item = store.item(id: itemID) else { return }
        ReminderEditor.show(for: item, store: store)
    }

    @objc func archive() {
        store.archive(id: itemID)
    }

    @objc func togglePin() {
        store.togglePin(id: itemID)
    }

    @objc func remove() {
        store.remove(id: itemID)
    }

    private func addMenuItem(_ menu: NSMenu, title: String, action: Selector) {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        entry.target = self
        menu.addItem(entry)
    }

    private func contentText(for item: ShelfItem) -> String {
        switch item.kind {
        case .todo:
            return item.todoText
        case .recentFiles:
            return store.sortedRecentFiles.prefix(20).map { $0.path ?? $0.title }.joined(separator: "\n")
        default:
            return item.text ?? ""
        }
    }
}
