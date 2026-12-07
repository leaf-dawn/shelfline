import Foundation

final class ShelfStore {
    private(set) var items: [ShelfItem] = []
    private(set) var recentFiles: [ShelfItem] = []
    private(set) var deletedItems: [ShelfItem] = []
    private(set) var noteDraft: String?
    private(set) var customGroups: [String] = []
    private(set) var customTags: [String] = []
    private(set) var storageNotice: String?
    var didChange: (() -> Void)?

    private let repository: ShelfStateRepository
    private let isPreview: Bool
    private var hiddenPaths: Set<String> = []
    private var lastRemoved: ShelfItem?
    private var orderedIDs: [UUID] = []
    private var revision = 0
    private var committedSnapshot: UndoSnapshot?
    private var undoStack: [UndoSnapshot] = []
    private var redoStack: [UndoSnapshot] = []
    private var isRestoringSnapshot = false
    private static let undoLimit = 40

    private struct UndoSnapshot {
        var items: [ShelfItem]
        var recentFiles: [ShelfItem]
        var deletedItems: [ShelfItem]
        var noteDraft: String?
        var customGroups: [String]
        var customTags: [String]
        var hiddenPaths: Set<String>
        var orderedIDs: [UUID]
        var lastRemoved: ShelfItem?
    }

    init(preview: Bool = false, stateURL: URL? = nil) {
        isPreview = preview
        let resolvedStateURL: URL
        if let stateURL {
            resolvedStateURL = stateURL
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            resolvedStateURL = support
                .appendingPathComponent("Shelfline", isDirectory: true)
                .appendingPathComponent("state.json")
        }
        repository = ShelfStateRepository(stateURL: resolvedStateURL)
        do {
            try FileManager.default.createDirectory(
                at: resolvedStateURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
        } catch {
            NSLog("Shelfline 无法创建状态目录: \(error.localizedDescription)")
        }
        if !preview { load() }
        committedSnapshot = currentSnapshot()
    }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    var sortedItems: [ShelfItem] {
        let order = Dictionary(uniqueKeysWithValues: orderedIDs.enumerated().map { ($1, $0) })
        return items.filter { !$0.archived }.sorted {
            if let left = $0.normalizedX, let right = $1.normalizedX, left != right {
                return left < right
            }
            if ($0.normalizedX == nil) != ($1.normalizedX == nil) {
                return $0.normalizedX != nil
            }
            if $0.isPinned != $1.isPinned { return $0.isPinned }
            let left = order[$0.id] ?? Int.max
            let right = order[$1.id] ?? Int.max
            if left != right { return left < right }
            return $0.createdAt > $1.createdAt
        }
    }

    var visibleItems: [ShelfItem] {
        let active = sortedItems
        let topIDs = Set(Dictionary(grouping: active.compactMap { item -> (UUID, ShelfItem)? in
            item.stackID.map { ($0, item) }
        }, by: { $0.0 }).values.compactMap { stack in
            stack.map(\.1).max { ($0.stackIndex ?? 0) < ($1.stackIndex ?? 0) }?.id
        })
        return active.filter { $0.stackID == nil || topIDs.contains($0.id) }
    }

    var sortedRecentFiles: [ShelfItem] {
        recentFiles.sorted { $0.createdAt > $1.createdAt }
    }

    var availableGroups: [String] {
        Set(customGroups + items.compactMap(\.group)).sorted()
    }

    var availableTags: [String] {
        Set(customTags + items.flatMap(\.tagList)).sorted()
    }

    func item(id: ShelfItem.ID) -> ShelfItem? {
        items.first { $0.id == id }
    }

    func searchLibrary(query: String = "", group: String? = nil, tag: String? = nil) -> [ShelfItem] {
        items.filter { matches($0, query: query, group: group, tag: tag) }.sorted { $0.createdAt > $1.createdAt }
    }

    func searchDeleted(query: String = "", group: String? = nil, tag: String? = nil) -> [ShelfItem] {
        deletedItems.filter { matches($0, query: query, group: group, tag: tag) }.sorted { $0.createdAt > $1.createdAt }
    }

    func searchHistory(on date: Date, query: String = "") -> [ShelfItem] {
        (searchLibrary(query: query) + searchDeleted(query: query))
            .filter { Calendar.current.isDate($0.createdAt, inSameDayAs: date) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func isDeleted(id: ShelfItem.ID) -> Bool {
        deletedItems.contains { $0.id == id }
    }

    private func matches(_ item: ShelfItem, query: String, group: String?, tag: String?) -> Bool {
        if let group {
            if group.isEmpty {
                guard item.group == nil else { return false }
            } else {
                guard item.group?.caseInsensitiveCompare(group) == .orderedSame else { return false }
            }
        }
        if let tag, !item.tagList.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) {
            return false
        }
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return true }
        let fields = [item.title, item.text, item.path, item.todoText, item.group, item.tags?.joined(separator: " ")]
        return fields.compactMap { $0 }.contains { $0.lowercased().contains(query) }
    }

    func addFile(url: URL, kind: ShelfItemKind, origin: ShelfItemOrigin, date: Date = Date(), sessionOnly: Bool = false) {
        let path = url.path
        if origin == .manual { hiddenPaths.remove(path) }
        guard !hiddenPaths.contains(path), !items.contains(where: { $0.path == path }) else { return }
        deletedItems.removeAll { $0.path == path }
        var item = ShelfItem.file(url: url, kind: kind, origin: origin, date: date, sessionOnly: sessionOnly)
        if item.normalizedX == nil { item.normalizedX = nextAvailablePosition(for: item.kind) }
        items.append(item)
        if !orderedIDs.contains(item.id) { orderedIDs.append(item.id) }
        recordRecent(item)
        trim()
        commit(undoable: origin == .manual)
    }

    func restoreFile(id: ShelfItem.ID) {
        guard var item = recentFiles.first(where: { $0.id == id }),
              !items.contains(where: { $0.path == item.path }) else { return }
        if let path = item.path { hiddenPaths.remove(path) }
        deletedItems.removeAll { $0.id == id }
        if lastRemoved?.id == id { lastRemoved = nil }
        if item.normalizedX == nil { item.normalizedX = nextAvailablePosition(for: item.kind) }
        items.append(item)
        if !orderedIDs.contains(item.id) { orderedIDs.append(item.id) }
        trim()
        commit()
    }

    func removeRecentFile(id: ShelfItem.ID) {
        recentFiles.removeAll { $0.id == id }
        commit()
    }

    @discardableResult
    func addNote(text: String) -> ShelfItem {
        var note = ShelfItem.note(text: text)
        note.normalizedX = nextAvailablePosition(for: .note)
        items.append(note)
        if !orderedIDs.contains(note.id) { orderedIDs.append(note.id) }
        noteDraft = nil
        trim()
        commit()
        return note
    }

    @discardableResult
    func addTodo(todos: [TodoItem] = []) -> ShelfItem {
        var todo = ShelfItem.todo(todos: todos)
        todo.normalizedX = nextAvailablePosition(for: .todo)
        items.append(todo)
        orderedIDs.append(todo.id)
        trim()
        commit()
        return todo
    }

    @discardableResult
    func addRecentFilesCard() -> ShelfItem {
        if let existing = items.first(where: { $0.kind == .recentFiles }) { return existing }
        var card = ShelfItem.recentFiles()
        card.normalizedX = nextAvailablePosition(for: .recentFiles)
        items.append(card)
        orderedIDs.append(card.id)
        trim()
        commit()
        return card
    }

    @discardableResult
    func addLink(url: URL, title: String? = nil) -> ShelfItem {
        let absolute = url.absoluteString
        if let existing = items.first(where: { $0.kind == .link && $0.path == absolute }) {
            return existing
        }
        deletedItems.removeAll { $0.kind == .link && $0.path == absolute }
        var item = ShelfItem.link(url: url, title: title)
        item.normalizedX = nextAvailablePosition(for: .link)
        items.append(item)
        if !orderedIDs.contains(item.id) { orderedIDs.append(item.id) }
        trim()
        commit()
        return item
    }

    func moveItem(id: ShelfItem.ID, toNormalizedX position: Double, notify: Bool = true) {
        guard let item = item(id: id) else { return }
        let position = min(1, max(0, position))
        for index in items.indices where items[index].id == id || (item.stackID != nil && items[index].stackID == item.stackID) {
            items[index].normalizedX = position
        }
        if notify {
            commit()
        } else {
            save()
        }
    }

    /// 批量写回整理后的横向位置；同一叠的卡片保持对齐。不触发界面刷新，
    /// 避免布局过程中的保存再次触发重新布局。
    func setNormalizedPositions(_ positions: [ShelfItem.ID: Double]) {
        guard !positions.isEmpty else { return }
        var changed = false
        for (id, rawPosition) in positions {
            guard let target = items.first(where: { $0.id == id }) else { continue }
            let clamped = min(1, max(0, rawPosition))
            let ids: Set<ShelfItem.ID>
            if let stackID = target.stackID {
                ids = Set(items.filter { $0.stackID == stackID }.map(\.id))
            } else {
                ids = [id]
            }
            for index in items.indices where ids.contains(items[index].id) {
                if items[index].normalizedX != clamped {
                    items[index].normalizedX = clamped
                    changed = true
                }
            }
        }
        if changed { save() }
    }

    func updateNote(id: ShelfItem.ID, text: String) {
        guard let index = items.firstIndex(where: { $0.id == id && $0.kind == .note }) else { return }
        items[index].text = text
        let firstLine = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? "便签"
        items[index].title = String(firstLine.prefix(40))
        items[index].createdAt = Date()
        commit()
    }

    func updateTodos(id: ShelfItem.ID, todos: [TodoItem]) {
        guard let index = items.firstIndex(where: { $0.id == id && $0.kind == .todo }) else { return }
        items[index].todos = todos
        items[index].createdAt = Date()
        commit()
    }

    func updateMetadata(id: ShelfItem.ID, group: String?, tags: [String]) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let cleanGroup = group?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTags = Set(tags.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })
        items[index].group = cleanGroup?.isEmpty == false ? cleanGroup : nil
        items[index].tags = cleanTags.sorted()
        commit()
    }

    func createGroup(_ name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !availableGroups.contains(name) else { return }
        customGroups.append(name)
        customGroups.sort()
        commit()
    }

    func createTag(_ name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !availableTags.contains(name) else { return }
        customTags.append(name)
        customTags.sort()
        commit()
    }

    func renameGroup(_ oldName: String, to newName: String) {
        let replacement = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        for index in items.indices where items[index].group == oldName {
            items[index].group = replacement.isEmpty ? nil : replacement
        }
        for index in deletedItems.indices where deletedItems[index].group == oldName {
            deletedItems[index].group = replacement.isEmpty ? nil : replacement
        }
        customGroups = customGroups.map { $0 == oldName ? replacement : $0 }.filter { !$0.isEmpty }
        customGroups = Array(Set(customGroups)).sorted()
        commit()
    }

    func deleteGroup(_ name: String, deleteContent: Bool) {
        if deleteContent {
            deletedItems.removeAll { $0.group == name }
            let removed = items.filter { $0.group == name }
            deletedItems.append(contentsOf: removed)
            items.removeAll { $0.group == name }
        } else {
            for index in items.indices where items[index].group == name { items[index].group = nil }
            for index in deletedItems.indices where deletedItems[index].group == name { deletedItems[index].group = nil }
        }
        customGroups.removeAll { $0 == name }
        commit()
    }

    func renameTag(_ oldName: String, to newName: String) {
        let replacement = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !replacement.isEmpty else { return }
        for index in items.indices where items[index].tagList.contains(oldName) {
            items[index].tags = Set(items[index].tagList.map { $0 == oldName ? replacement : $0 }).sorted()
        }
        for index in deletedItems.indices where deletedItems[index].tagList.contains(oldName) {
            deletedItems[index].tags = Set(deletedItems[index].tagList.map { $0 == oldName ? replacement : $0 }).sorted()
        }
        customTags = customTags.map { $0 == oldName ? replacement : $0 }
        customTags = Array(Set(customTags)).sorted()
        commit()
    }

    func deleteTag(_ name: String, deleteContent: Bool) {
        if deleteContent {
            deletedItems.removeAll { $0.tagList.contains(name) }
            let removed = items.filter { $0.tagList.contains(name) }
            deletedItems.append(contentsOf: removed)
            items.removeAll { $0.tagList.contains(name) }
        } else {
            for index in items.indices { items[index].tags = items[index].tagList.filter { $0 != name } }
            for index in deletedItems.indices { deletedItems[index].tags = deletedItems[index].tagList.filter { $0 != name } }
        }
        customTags.removeAll { $0 == name }
        commit()
    }

    @discardableResult
    func applySmartOrganization() -> Int {
        var updated = 0
        for index in items.indices {
            let suggestion = SmartClassification.metadata(for: items[index])
            var changed = false
            if items[index].group == nil {
                items[index].group = suggestion.group
                changed = true
            }
            let tags = Set(items[index].tagList).union(suggestion.tags)
            if tags.count != items[index].tagList.count {
                items[index].tags = tags.sorted()
                changed = true
            }
            if changed { updated += 1 }
        }
        if updated > 0 { commit() }
        return updated
    }

    func updateNoteDraft(_ text: String) {
        noteDraft = text.isEmpty ? nil : text
        commit()
    }

    func setReminder(id: ShelfItem.ID, date: Date?) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].reminderAt = date
        commit()
    }

    func mergeItem(id: ShelfItem.ID, onto targetID: ShelfItem.ID) {
        guard id != targetID,
              let sourceIndex = items.firstIndex(where: { $0.id == id }),
              let targetIndex = items.firstIndex(where: { $0.id == targetID }) else { return }
        let previousStackID = items[sourceIndex].stackID
        let stackID = items[targetIndex].stackID ?? UUID()
        let position = items[targetIndex].normalizedX
        items[targetIndex].stackID = stackID
        items[targetIndex].stackIndex = items[targetIndex].stackIndex ?? 0
        let nextIndex = (items.filter { $0.stackID == stackID }.compactMap(\.stackIndex).max() ?? -1) + 1
        items[sourceIndex].stackID = stackID
        items[sourceIndex].stackIndex = nextIndex
        items[sourceIndex].normalizedX = position
        normalizeStack(previousStackID)
        normalizeStack(stackID)
        commit()
    }

    func splitItem(id: ShelfItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }), let stackID = items[index].stackID else { return }
        items[index].stackID = nil
        items[index].stackIndex = nil
        items[index].normalizedX = nextAvailablePosition(for: items[index].kind)
        normalizeStack(stackID)
        commit()
    }

    func cycleStack(id: ShelfItem.ID, forward: Bool) {
        guard let stackID = items.first(where: { $0.id == id })?.stackID else { return }
        var indices = items.indices.filter { items[$0].stackID == stackID }.sorted {
            (items[$0].stackIndex ?? 0) < (items[$1].stackIndex ?? 0)
        }
        guard indices.count > 1 else { return }
        if forward {
            indices.append(indices.removeFirst())
        } else {
            indices.insert(indices.removeLast(), at: 0)
        }
        for (page, index) in indices.enumerated() { items[index].stackIndex = page }
        commit()
    }

    func stackCount(for id: ShelfItem.ID) -> Int {
        guard let stackID = items.first(where: { $0.id == id })?.stackID else { return 1 }
        return items.count { $0.stackID == stackID }
    }

    func stackPage(for id: ShelfItem.ID) -> Int {
        (items.first(where: { $0.id == id })?.stackIndex ?? 0) + 1
    }

    func revealStackItem(id: ShelfItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }), let stackID = items[index].stackID else { return }
        let maximum = items.filter { $0.stackID == stackID }.compactMap(\.stackIndex).max() ?? 0
        guard items[index].stackIndex != maximum else { return }
        items[index].stackIndex = maximum + 1
        commit()
    }

    private func normalizeStack(_ stackID: UUID?) {
        guard let stackID else { return }
        let indices = items.indices.filter { items[$0].stackID == stackID }.sorted {
            (items[$0].stackIndex ?? 0) < (items[$1].stackIndex ?? 0)
        }
        if indices.count == 1, let index = indices.first {
            items[index].stackID = nil
            items[index].stackIndex = nil
            return
        }
        for (page, index) in indices.enumerated() { items[index].stackIndex = page }
    }

    func archive(id: ShelfItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isArchived = true
        commit()
    }

    func restore(id: ShelfItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isArchived = false
        commit()
    }

    func togglePin(id: ShelfItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isPinned.toggle()
        commit()
    }

    func remove(id: ShelfItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let item = items.remove(at: index)
        lastRemoved = item
        deletedItems.removeAll { $0.id == item.id }
        deletedItems.append(item)
        if let path = item.path, item.origin != .manual && item.origin != .clipboard {
            hiddenPaths.insert(path)
        }
        NotificationCenter.default.post(
            name: .shelflineItemDidRemove,
            object: nil,
            userInfo: ["title": item.title]
        )
        commit()
    }

    func undoLastRemoval() {
        if canUndo {
            undo()
        } else if let item = lastRemoved {
            restoreDeleted(id: item.id)
        }
    }

    func restoreDeleted(id: ShelfItem.ID) {
        guard let item = deletedItems.first(where: { $0.id == id }) else { return }
        deletedItems.removeAll { $0.id == id }
        if let path = item.path { hiddenPaths.remove(path) }
        if !items.contains(where: { $0.id == item.id }) {
            items.append(item)
            if !orderedIDs.contains(item.id) { orderedIDs.append(item.id) }
            trim()
        }
        if lastRemoved?.id == id { lastRemoved = nil }
        commit()
    }

    func deletePermanently(id: ShelfItem.ID) {
        deletedItems.removeAll { $0.id == id }
        if lastRemoved?.id == id { lastRemoved = nil }
        commit()
    }

    func emptyTrash() {
        deletedItems.removeAll()
        lastRemoved = nil
        commit()
    }

    func clearUnpinned() {
        lastRemoved = nil
        let removed = items.filter { !$0.isPinned && !$0.archived }
        for item in removed {
            if let path = item.path, item.origin != .manual && item.origin != .clipboard {
                hiddenPaths.insert(path)
            }
        }
        deletedItems.append(contentsOf: removed)
        items.removeAll { !$0.isPinned && !$0.archived }
        commit()
    }

    private func recordRecent(_ item: ShelfItem) {
        guard !item.isSessionOnly, item.path != nil, item.kind != .application, item.kind != .link else { return }
        recentFiles.removeAll { $0.path == item.path }
        recentFiles.insert(item, at: 0)
        if recentFiles.count > 200 {
            recentFiles = Array(recentFiles.prefix(200))
        }
    }

    private func nextAvailablePosition(for kind: ShelfItemKind = .file) -> Double {
        let canvas = CardMetrics.designCanvasWidth - CardMetrics.edgeMargin * 2
        let toNormalized = { (points: CGFloat) in Double(points / canvas) }
        let padding = toNormalized(DesignTokens.Spacing.cardGap)
        let newHalf = toNormalized(CardMetrics.size(for: kind).width) / 2
        let existing = sortedItems.compactMap { item -> (center: Double, halfWidth: Double)? in
            guard let position = item.normalizedX else { return nil }
            return (position, toNormalized(CardMetrics.size(for: item.kind).width) / 2)
        }.sorted { $0.center < $1.center }

        guard let last = existing.last else { return 0.5 }
        let trailing = last.center + last.halfWidth + padding + newHalf
        if trailing <= 0.97 - newHalf { return trailing }

        var cursor = 0.03 + newHalf
        for entry in existing {
            let neighborLeft = entry.center - entry.halfWidth
            if cursor + newHalf + padding <= neighborLeft { return cursor }
            cursor = max(cursor, entry.center + entry.halfWidth + padding + newHalf)
        }
        return min(cursor, 0.97 - newHalf)
    }

    private func trim() {
        let excess = sortedItems.count - 40
        guard excess > 0 else { return }
        let removable = Array(items
            .filter { !$0.isPinned && !$0.archived }
            .sorted { $0.createdAt < $1.createdAt }
            .prefix(excess))
        deletedItems.append(contentsOf: removable)
        let ids = removable.map(\.id)
        items.removeAll { ids.contains($0.id) }
    }

    func exportBackup(to url: URL) throws {
        try repository.export(makeSnapshot(revision: revision), to: url)
    }

    func importBackup(from url: URL) throws {
        let state = try repository.readBackup(from: url)
        apply(state)
        lastRemoved = nil
        storageNotice = nil
        commit()
    }

    private func load() {
        guard let state = repository.load() else {
            storageNotice = repository.lastError
            return
        }
        apply(state)
        storageNotice = repository.lastError
        if (state.schemaVersion ?? 0) < ShelfSavedState.currentSchemaVersion {
            save()
        }
    }

    private func apply(_ state: ShelfSavedState) {
        items = state.items.filter { !$0.isSessionOnly }
        recentFiles = state.recentFiles ?? []
        deletedItems = (state.deletedItems ?? []).filter { !$0.isSessionOnly }
        noteDraft = state.noteDraft
        customGroups = state.customGroups ?? []
        customTags = state.customTags ?? []
        hiddenPaths = state.hiddenPaths
        orderedIDs = state.orderedIDs ?? items.map(\.id)
        revision = state.revision ?? 0
        for item in items where !orderedIDs.contains(item.id) {
            orderedIDs.append(item.id)
        }
        for index in items.indices where items[index].normalizedX == nil {
            items[index].normalizedX = nextAvailablePosition(for: items[index].kind)
        }
    }

    private func currentSnapshot() -> UndoSnapshot {
        UndoSnapshot(
            items: items,
            recentFiles: recentFiles,
            deletedItems: deletedItems,
            noteDraft: noteDraft,
            customGroups: customGroups,
            customTags: customTags,
            hiddenPaths: hiddenPaths,
            orderedIDs: orderedIDs,
            lastRemoved: lastRemoved
        )
    }

    private func applyUndoSnapshot(_ snapshot: UndoSnapshot) {
        items = snapshot.items
        recentFiles = snapshot.recentFiles
        deletedItems = snapshot.deletedItems
        noteDraft = snapshot.noteDraft
        customGroups = snapshot.customGroups
        customTags = snapshot.customTags
        hiddenPaths = snapshot.hiddenPaths
        orderedIDs = snapshot.orderedIDs
        lastRemoved = snapshot.lastRemoved
    }

    func undo() {
        guard let snapshot = undoStack.popLast() else { return }
        if let current = committedSnapshot { redoStack.append(current) }
        isRestoringSnapshot = true
        applyUndoSnapshot(snapshot)
        isRestoringSnapshot = false
        commit(undoable: false)
    }

    func redo() {
        guard let snapshot = redoStack.popLast() else { return }
        if let current = committedSnapshot { undoStack.append(current) }
        isRestoringSnapshot = true
        applyUndoSnapshot(snapshot)
        isRestoringSnapshot = false
        commit(undoable: false)
    }

    private func commit(undoable: Bool = true) {
        if undoable, !isRestoringSnapshot, let previous = committedSnapshot {
            undoStack.append(previous)
            if undoStack.count > Self.undoLimit {
                undoStack.removeFirst(undoStack.count - Self.undoLimit)
            }
            redoStack.removeAll()
        }
        save()
        committedSnapshot = currentSnapshot()
        didChange?()
        NotificationCenter.default.post(name: .shelflineStoreDidChange, object: nil)
        NotificationCenter.default.post(
            name: .shelflineUndoAvailabilityDidChange,
            object: nil,
            userInfo: ["canUndo": canUndo, "canRedo": canRedo]
        )
    }

    private func save() {
        guard !isPreview else { return }
        do {
            try repository.save(makeSnapshot(revision: revision + 1))
            revision += 1
        } catch {
            storageNotice = error.localizedDescription
            NSLog("Shelfline 无法保存状态: \(error.localizedDescription)")
        }
    }

    private func makeSnapshot(revision: Int) -> ShelfSavedState {
        let persistentItems = items.filter {
            !$0.isSessionOnly && ($0.origin == .manual || $0.isPinned || $0.kind == .note || $0.archived)
        }
        return ShelfSavedState(
            schemaVersion: ShelfSavedState.currentSchemaVersion,
            revision: revision,
            items: persistentItems,
            hiddenPaths: hiddenPaths,
            recentFiles: recentFiles.filter { !$0.isSessionOnly },
            orderedIDs: orderedIDs,
            deletedItems: deletedItems.filter { !$0.isSessionOnly },
            noteDraft: noteDraft,
            customGroups: customGroups,
            customTags: customTags
        )
    }
}
