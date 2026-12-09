import AppKit
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = ShelfStore(preview: CommandLine.arguments.contains { $0.hasPrefix("--render-preview=") })
    private lazy var watchingController = FolderWatchingController(store: store)
    private lazy var reminderController = ReminderController(store: store)
    private lazy var hotkeyController = HotkeyController()
    private lazy var quickCaptureController = QuickCaptureController(store: store)
    private var hotkeySettingsController: HotkeySettingsController?
    private var lineController: LinePanelController?
    private var commandPaletteController: CommandPaletteController?

    private var recentFilesController: RecentFilesController?
    private var libraryController: LibraryController?
    private var calendarController: CalendarController?
    private var todayController: TodayController?
    private var classificationManagerController: ClassificationManagerController?
    private var alwaysVisibleItem: NSMenuItem?
    private var watchedFoldersMenu: NSMenu?
    private var appearanceMenu: NSMenu?

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppearanceController.shared.apply()
        if let argument = CommandLine.arguments.first(where: { $0.hasPrefix("--preview-theme=") }),
           let theme = ShelfTheme(rawValue: String(argument.dropFirst("--preview-theme=".count))) {
            AppearanceController.shared.previewTheme(theme)
        }
        let line = LinePanelController(store: store)
        lineController = line
        line.onAction = { [weak self] action in self?.handleCardAction(action) }
        line.onCommandPalette = { [weak self] in self?.showCommandPalette() }
        quickCaptureController.onCreated = { [weak self] item in
            self?.lineController?.revealItem(id: item.id)
        }
        reminderController.onReveal = { [weak self] id in self?.lineController?.revealItem(id: id) }
        if !CommandLine.arguments.contains(where: { $0.hasPrefix("--render-preview=") }) {
            reminderController.start()
        }
        configureStatusItem()
        watchingController.start()
        hotkeyController.onAction = { [weak self] action in self?.handleHotkeyAction(action) }
        hotkeyController.start()
        presentStorageNoticeIfNeeded()
        if !CommandLine.arguments.contains(where: { $0.hasPrefix("--render-preview=") }) {
            line.presentCollapsed()
        }
        if CommandLine.arguments.contains("--show-line") {
            line.keepsVisible = true
            line.show()
        }
        if CommandLine.arguments.contains("--show-capture") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.quickCaptureController.show()
            }
        }
        if let argument = CommandLine.arguments.first(where: { $0.hasPrefix("--render-preview=") }) {
            let note = store.addNote(text: "把灵感挂在屏幕顶部\n单击编辑，拖出文字")
            if CommandLine.arguments.contains("--exercise-long-note") {
                store.addNote(text: "# 项目复盘\n**本周重点**：把卡片系统做扎实\n- [x] 统一点击语义\n- [ ] 便签支持 Markdown 预览\n- 待办卡片行内编辑\n> 保持专注，少做一点但做透\n`⌘K` 打开命令面板")
            }
            let info = Bundle.main.bundleURL.appendingPathComponent("Contents/Info.plist")
            store.addFile(url: info, kind: .file, origin: .manual)
            let todo = store.addTodo(todos: [
                TodoItem(text: "整理今天的任务", dueDate: Calendar.current.startOfDay(for: Date())),
                TodoItem(text: "回复重要邮件", isCompleted: true),
                TodoItem(text: "准备周会材料", dueDate: Calendar.current.date(byAdding: .day, value: 2, to: Calendar.current.startOfDay(for: Date())))
            ])
            store.updateMetadata(id: note.id, group: "灵感", tags: ["工作", "想法"])
            store.updateMetadata(id: todo.id, group: "个人", tags: ["今日"])
            if CommandLine.arguments.contains("--exercise-many-todos") {
                var items = todo.todos ?? []
                for index in items.count + 1...16 {
                    items.append(TodoItem(text: "待办事项 \(index)"))
                }
                store.updateTodos(id: todo.id, todos: items)
            }
            if CommandLine.arguments.contains("--exercise-stack") {
                let base = store.addNote(text: "叠放底部\n这是另一张纸")
                store.mergeItem(id: note.id, onto: base.id)
            }
            store.addRecentFilesCard()
            store.addLink(url: URL(string: "https://www.apple.com/macos/")!, title: "macOS 新特性")
            store.addFile(url: Bundle.main.bundleURL, kind: .application, origin: .manual)
            if CommandLine.arguments.contains("--exercise-overflow") {
                for index in 1...9 {
                    _ = store.addNote(text: "溢出测试 \(index)\n用来把绳子排满")
                }
            }
            if CommandLine.arguments.contains("--exercise-overflow-end") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    if let last = self.store.visibleItems.last {
                        line.revealItem(id: last.id)
                    }
                }
            }
            if CommandLine.arguments.contains("--exercise-reorder") {
                store.moveItem(id: note.id, toNormalizedX: 0.2)
            }
            if CommandLine.arguments.contains("--exercise-note-edit") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    line.beginEditing(itemID: note.id)
                }
            }
            if CommandLine.arguments.contains("--exercise-filter") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    line.beginFilter()
                }
            }
            let showsCommandPalette = CommandLine.arguments.contains("--exercise-command-palette")
            if showsCommandPalette {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    self?.presentCommandPalette(query: "便签")
                }
            }
            let path = String(argument.dropFirst("--render-preview=".count))
            let showsTrash = CommandLine.arguments.contains("--exercise-trash")
            let showsLibrary = CommandLine.arguments.contains("--exercise-library") || showsTrash
            let showsCalendar = CommandLine.arguments.contains("--exercise-calendar")
            let showsToday = CommandLine.arguments.contains("--exercise-today")
            if showsToday {
                store.setReminder(id: note.id, date: Date())
            }
            if showsTrash { store.remove(id: note.id) }
            if showsLibrary {
                if !showsTrash, let infoItem = store.items.first(where: { $0.path == info.path }) {
                    store.archive(id: infoItem.id)
                }
                if showsTrash {
                    showLibrary()
                    libraryController?.showTrash()
                } else {
                    showLibrary()
                }
            }
            if showsCalendar { showCalendar() }
            if showsToday { showToday() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                if CommandLine.arguments.contains("--preview-hold") { return }
                if showsCommandPalette {
                    self.commandPaletteController?.savePreview(to: URL(fileURLWithPath: path))
                } else if showsToday {
                    self.todayController?.savePreview(to: URL(fileURLWithPath: path))
                } else if showsCalendar {
                    self.calendarController?.savePreview(to: URL(fileURLWithPath: path))
                } else if showsLibrary {
                    self.libraryController?.savePreview(to: URL(fileURLWithPath: path))
                } else {
                    line.savePreview(to: URL(fileURLWithPath: path))
                }
                NSApp.terminate(nil)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        watchingController.stop()
        hotkeyController.stop()
    }

    private func presentStorageNoticeIfNeeded() {
        guard let notice = store.storageNotice else { return }
        let alert = NSAlert()
        alert.messageText = "Shelfline 数据保护提示"
        alert.informativeText = notice
        alert.alertStyle = .warning
        alert.addButton(withTitle: "知道了")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func configureStatusItem() {
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.image = NSImage(systemSymbolName: "link", accessibilityDescription: "Shelfline")
        status.button?.toolTip = "Shelfline"

        let menu = NSMenu()
        menu.addItem(makeMenuItem("命令面板…", action: #selector(showCommandPalette), key: "k"))
        menu.addItem(makeMenuItem("快速捕获…", action: #selector(showQuickCapture)))
        menu.addItem(makeMenuItem("新建便签", action: #selector(newNote), key: "n"))
        menu.addItem(makeMenuItem("新建待办事项", action: #selector(newTodo)))
        menu.addItem(makeMenuItem("添加链接…", action: #selector(addLink)))
        menu.addItem(makeMenuItem("添加应用…", action: #selector(addApplications)))
        menu.addItem(makeMenuItem("添加最近文件卡片", action: #selector(addRecentFilesCard)))
        menu.addItem(makeMenuItem("粘贴为便签", action: #selector(pasteNote), key: "v"))
        menu.addItem(makeMenuItem("显示 / 隐藏晾衣绳", action: #selector(toggleLine), key: "t"))
        menu.addItem(makeMenuItem("最近文件…", action: #selector(showRecentFiles), key: "r"))
        menu.addItem(makeMenuItem("内容库…", action: #selector(showLibrary), key: "l"))
        menu.addItem(makeMenuItem("今日视图…", action: #selector(showToday), key: "y"))
        menu.addItem(makeMenuItem("日历历史…", action: #selector(showCalendar), key: "d"))
        menu.addItem(makeMenuItem("分类管理…", action: #selector(showClassificationManager)))
        menu.addItem(makeMenuItem("导出 TXT…", action: #selector(exportTXT)))
        menu.addItem(makeMenuItem("导出 DOCX…", action: #selector(exportDOCX)))
        menu.addItem(makeMenuItem("导出备份…", action: #selector(exportBackup)))
        menu.addItem(makeMenuItem("导入备份…", action: #selector(importBackup)))
        menu.addItem(makeMenuItem("智能整理", action: #selector(organizeIntelligently)))
        menu.addItem(.separator())

        let foldersItem = NSMenuItem(title: "监控文件夹", action: nil, keyEquivalent: "")
        let foldersMenu = NSMenu()
        foldersMenu.delegate = self
        foldersMenu.addItem(NSMenuItem(title: "添加监控文件夹…", action: nil, keyEquivalent: ""))
        foldersItem.submenu = foldersMenu
        watchedFoldersMenu = foldersMenu
        menu.addItem(foldersItem)

        let appearanceItem = NSMenuItem(title: "外观", action: nil, keyEquivalent: "")
        let themesMenu = NSMenu()
        themesMenu.delegate = self
        for theme in ShelfTheme.allCases {
            let item = makeMenuItem(theme.displayName, action: #selector(selectTheme))
            item.representedObject = theme.rawValue
            themesMenu.addItem(item)
        }
        appearanceItem.submenu = themesMenu
        appearanceMenu = themesMenu
        menu.addItem(appearanceItem)
        menu.addItem(makeMenuItem("快捷键…", action: #selector(showHotkeySettings)))

        let alwaysVisible = makeMenuItem("面板常显（不自动收起）", action: #selector(toggleAlwaysVisible))
        alwaysVisibleItem = alwaysVisible
        menu.addItem(alwaysVisible)
        menu.addItem(makeMenuItem("清空未固定卡片", action: #selector(clearUnpinned)))
        menu.addItem(.separator())
        menu.addItem(makeMenuItem("退出 Shelfline", action: #selector(quit), key: "q"))
        menu.delegate = self
        status.menu = menu
    }

    private func makeMenuItem(_ title: String, action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    func menuWillOpen(_ menu: NSMenu) {
        alwaysVisibleItem?.state = lineController?.keepsVisible == true ? .on : .off
        if menu == appearanceMenu {
            for item in menu.items {
                item.state = item.representedObject as? String == AppearanceController.shared.theme.rawValue ? .on : .off
            }
            return
        }
        guard menu == watchedFoldersMenu else { return }
        menu.removeAllItems()
        menu.addItem(makeMenuItem("添加监控文件夹…", action: #selector(addWatchedFolders)))
        let paths = watchingController.watchedFolderPaths.sorted()
        if !paths.isEmpty { menu.addItem(.separator()) }
        for path in paths {
            let name = URL(fileURLWithPath: path).lastPathComponent
            let item = makeMenuItem("移除“\(name)”", action: #selector(removeWatchedFolder))
            item.representedObject = path
            menu.addItem(item)
        }
    }

    private func handleHotkeyAction(_ action: HotkeyAction) {
        switch action {
        case .quickCapture: showQuickCapture()
        case .toggleLine: toggleLine()
        case .newNote: newNote()
        case .pasteNote: pasteNote()
        case .library: showLibrary()
        }
    }

    private func handleCardAction(_ action: CardMenuAction) {
        switch action {
        case .newNote: newNote()
        case .newTodo: newTodo()
        case .addLink: addLink()
        case .addApplication: addApplications()
        case .addRecentFilesCard: addRecentFilesCard()
        case .openRecentFiles: showRecentFiles()
        case .openLibrary: showLibrary()
        case .openCalendar: showCalendar()
        }
    }

    @objc private func showQuickCapture() {
        quickCaptureController.show()
    }

    @objc private func showCommandPalette() {
        presentCommandPalette()
    }

    private func presentCommandPalette(query: String = "") {
        if commandPaletteController == nil {
            commandPaletteController = CommandPaletteController(commands: makeCommands())
        }
        commandPaletteController?.show(query: query)
    }

    private func makeCommands() -> [CommandPaletteCommand] {
        var commands: [CommandPaletteCommand] = [
            CommandPaletteCommand(
                title: "快速捕获",
                subtitle: "记一条便签、待办或文件路径",
                symbolName: "bolt"
            ) { [weak self] in self?.showQuickCapture() },
            CommandPaletteCommand(
                title: "新建便签",
                subtitle: "在晾衣绳上挂一张空白便签",
                symbolName: "note.text"
            ) { [weak self] in self?.newNote() },
            CommandPaletteCommand(
                title: "新建待办事项",
                subtitle: "添加一张待办卡片",
                symbolName: "checklist"
            ) { [weak self] in self?.newTodo() },
            CommandPaletteCommand(
                title: "添加链接…",
                subtitle: "粘贴网址，挂成链接卡",
                symbolName: "link"
            ) { [weak self] in self?.addLink() },
            CommandPaletteCommand(
                title: "添加应用…",
                subtitle: "把常用应用挂到绳子上",
                symbolName: "square.grid.2x2"
            ) { [weak self] in self?.addApplications() },
            CommandPaletteCommand(
                title: "添加最近文件卡片",
                subtitle: "自动汇总最近打开的文件",
                symbolName: "clock.arrow.circlepath"
            ) { [weak self] in self?.addRecentFilesCard() },
            CommandPaletteCommand(
                title: "粘贴为便签",
                subtitle: "把剪贴板内容挂到绳子上",
                symbolName: "doc.on.clipboard"
            ) { [weak self] in self?.pasteNote() },
            CommandPaletteCommand(
                title: "显示 / 隐藏晾衣绳",
                subtitle: "切换顶部卡片栏",
                symbolName: "link"
            ) { [weak self] in self?.toggleLine() },
            CommandPaletteCommand(
                title: "最近文件…",
                subtitle: "查看并恢复最近打开的文件",
                symbolName: "clock"
            ) { [weak self] in self?.showRecentFiles() },
            CommandPaletteCommand(
                title: "内容库…",
                subtitle: "浏览全部卡片、归档与回收站",
                symbolName: "books.vertical"
            ) { [weak self] in self?.showLibrary() },
            CommandPaletteCommand(
                title: "今日视图…",
                subtitle: "今天到期、提醒与最近完成",
                symbolName: "sun.max"
            ) { [weak self] in self?.showToday() },
            CommandPaletteCommand(
                title: "日历历史…",
                subtitle: "按日期回顾挂过的内容",
                symbolName: "calendar"
            ) { [weak self] in self?.showCalendar() },
            CommandPaletteCommand(
                title: "分类管理…",
                subtitle: "整理分组与标签",
                symbolName: "tag"
            ) { [weak self] in self?.showClassificationManager() },
            CommandPaletteCommand(
                title: "智能整理",
                subtitle: "自动补全分组和标签",
                symbolName: "wand.and.stars"
            ) { [weak self] in self?.organizeIntelligently() },
            CommandPaletteCommand(
                title: "导出 TXT…",
                subtitle: "导出全部卡片为纯文本",
                symbolName: "doc.plaintext"
            ) { [weak self] in self?.exportTXT() },
            CommandPaletteCommand(
                title: "导出 DOCX…",
                subtitle: "导出为 Word 文档",
                symbolName: "doc.richtext"
            ) { [weak self] in self?.exportDOCX() },
            CommandPaletteCommand(
                title: "导出备份…",
                subtitle: "保存完整 JSON 备份",
                symbolName: "arrow.down.doc"
            ) { [weak self] in self?.exportBackup() },
            CommandPaletteCommand(
                title: "导入备份…",
                subtitle: "从 JSON 备份恢复内容",
                symbolName: "arrow.up.doc"
            ) { [weak self] in self?.importBackup() },
            CommandPaletteCommand(
                title: "快捷键设置…",
                subtitle: "自定义全局快捷键",
                symbolName: "keyboard"
            ) { [weak self] in self?.showHotkeySettings() },
            CommandPaletteCommand(
                title: "面板常显：开 / 关",
                subtitle: "展开后不因指针移开而自动收起",
                symbolName: "pin"
            ) { [weak self] in self?.toggleAlwaysVisible() },
            CommandPaletteCommand(
                title: "清空未固定卡片",
                subtitle: "移除所有没有固定的卡片",
                symbolName: "trash"
            ) { [weak self] in self?.clearUnpinned() }
        ]
        for theme in ShelfTheme.allCases {
            commands.append(CommandPaletteCommand(
                title: "外观：\(theme.displayName)",
                subtitle: "切换整体配色主题",
                symbolName: "paintpalette"
            ) {
                AppearanceController.shared.setTheme(theme)
            })
        }
        return commands
    }

    @objc private func newNote() {
        let item = store.addNote(text: "")
        lineController?.revealItem(id: item.id)
        DispatchQueue.main.async { [weak self] in
            self?.lineController?.beginEditing(itemID: item.id)
        }
    }

    @objc private func newTodo() {
        let item = store.addTodo()
        lineController?.revealItem(id: item.id)
        DispatchQueue.main.async { [weak self] in
            self?.lineController?.beginAddingTodo(itemID: item.id)
        }
    }

    @objc private func addLink() {
        quickCaptureController.show(kind: .link)
    }

    @objc private func addApplications() {
        let panel = NSOpenPanel()
        panel.title = "选择要添加的应用"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            store.addFile(url: url, kind: .application, origin: .manual)
        }
        lineController?.show()
    }

    @objc private func addRecentFilesCard() {
        let item = store.addRecentFilesCard()
        lineController?.revealItem(id: item.id)
    }

    @objc private func pasteNote() {
        guard let text = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            NSSound.beep()
            return
        }
        store.addNote(text: text)
        lineController?.show()
    }

    @objc private func showRecentFiles() {
        if recentFilesController == nil {
            recentFilesController = RecentFilesController(store: store)
            recentFilesController?.onRestore = { [weak self] in self?.lineController?.show() }
        }
        recentFilesController?.show()
    }

    @objc private func showLibrary() {
        if libraryController == nil {
            libraryController = LibraryController(store: store)
            libraryController?.onReveal = { [weak self] id in self?.lineController?.revealItem(id: id) }
            libraryController?.onManageClassification = { [weak self] in self?.showClassificationManager() }
        }
        libraryController?.show()
    }

    @objc private func showCalendar() {
        if calendarController == nil {
            calendarController = CalendarController(store: store)
            calendarController?.onReveal = { [weak self] id in self?.lineController?.revealItem(id: id) }
        }
        calendarController?.show()
    }

    @objc private func showToday() {
        if todayController == nil {
            todayController = TodayController(store: store)
            todayController?.onReveal = { [weak self] id in self?.lineController?.revealItem(id: id) }
        }
        todayController?.show()
    }

    @objc private func showClassificationManager() {
        if classificationManagerController == nil {
            classificationManagerController = ClassificationManagerController(store: store)
        }
        classificationManagerController?.show()
    }

    @objc private func addWatchedFolders() {
        let panel = NSOpenPanel()
        panel.title = "选择要监控的文件夹"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        watchingController.addWatchedFolders(at: panel.urls)
    }

    @objc private func removeWatchedFolder(_ sender: NSMenuItem) {
        guard let path = sender.representedObject as? String else { return }
        watchingController.removeWatchedFolder(atPath: path)
    }

    @objc private func organizeIntelligently() {
        let count = store.applySmartOrganization()
        showBackupResult("智能整理完成", message: "已为 \(count) 张卡片补全分组或标签，人工分类保持不变。")
    }

    @objc private func exportTXT() {
        exportDocument(format: .txt)
    }

    @objc private func exportDOCX() {
        exportDocument(format: .docx)
    }

    private func exportDocument(format: DocumentFormat) {
        let panel = NSSavePanel()
        panel.title = "导出 \(format.displayName)"
        panel.allowedContentTypes = format == .txt ? [.plainText] : (UTType(filenameExtension: "docx").map { [$0] } ?? [])
        panel.nameFieldStringValue = "Shelfline-Export.\(format.rawValue)"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try DocumentExporter.export(items: store.items, format: format, to: url)
            showBackupResult("导出完成", message: url.path)
        } catch {
            showBackupResult("导出失败", message: error.localizedDescription)
        }
    }

    @objc private func exportBackup() {
        let panel = NSSavePanel()
        panel.title = "导出 Shelfline 备份"
        panel.allowedContentTypes = [.json]
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        panel.nameFieldStringValue = "Shelfline-Backup-\(formatter.string(from: Date())).json"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.exportBackup(to: url)
            showBackupResult("备份已导出", message: url.path)
        } catch {
            showBackupResult("导出失败", message: error.localizedDescription)
        }
    }

    @objc private func importBackup() {
        let panel = NSOpenPanel()
        panel.title = "选择 Shelfline 备份"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let confirmation = NSAlert()
        confirmation.messageText = "导入并替换当前内容？"
        confirmation.informativeText = "导入前会保留当前滚动备份。格式校验失败时不会改变任何内容。"
        confirmation.addButton(withTitle: "导入")
        confirmation.addButton(withTitle: "取消")
        guard confirmation.runModal() == .alertFirstButtonReturn else { return }
        do {
            try store.importBackup(from: url)
            showBackupResult("备份已导入", message: "卡片、分类、归档、回收站和草稿已恢复。")
        } catch {
            showBackupResult("导入失败", message: error.localizedDescription)
        }
    }

    private func showBackupResult(_ title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "知道了")
        alert.runModal()
    }

    @objc private func toggleLine() {
        lineController?.toggle()
    }

    @objc private func showHotkeySettings() {
        if hotkeySettingsController == nil {
            hotkeySettingsController = HotkeySettingsController(controller: hotkeyController)
        }
        hotkeySettingsController?.show()
    }

    @objc private func selectTheme(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String, let theme = ShelfTheme(rawValue: rawValue) else { return }
        AppearanceController.shared.setTheme(theme)
    }

    @objc private func toggleAlwaysVisible() {
        guard let lineController else { return }
        lineController.keepsVisible.toggle()
        alwaysVisibleItem?.state = lineController.keepsVisible ? .on : .off
    }

    @objc private func clearUnpinned() {
        store.clearUnpinned()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
