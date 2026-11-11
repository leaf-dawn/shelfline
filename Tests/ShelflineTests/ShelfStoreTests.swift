import XCTest
@testable import Shelfline

final class ShelfStoreTests: XCTestCase {
    private var directory: URL!
    private var stateURL: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        stateURL = directory.appendingPathComponent("state.json")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testTodoChangesPersistAcrossReload() {
        let store = makeStore()
        let card = store.addTodo(todos: [TodoItem(text: "初始任务")])
        store.updateTodos(id: card.id, todos: [TodoItem(text: "初始任务", isCompleted: true)])

        let reloaded = makeStore()
        XCTAssertEqual(reloaded.items.count, 1)
        XCTAssertEqual(reloaded.items[0].todos?.first?.text, "初始任务")
        XCTAssertEqual(reloaded.items[0].todos?.first?.isCompleted, true)
    }

    func testManualCardPositionIsClampedAndPersisted() {
        let store = makeStore()
        let note = store.addNote(text: "自由位置")
        store.moveItem(id: note.id, toNormalizedX: 1.4, notify: false)

        let reloaded = makeStore()
        XCTAssertEqual(reloaded.item(id: note.id)?.normalizedX, 1)
    }

    func testSessionOnlyFileIsNotPersisted() {
        let store = makeStore()
        let file = directory.appendingPathComponent("temporary.png")
        store.addFile(url: file, kind: .image, origin: .clipboard, sessionOnly: true)

        let reloaded = makeStore()
        XCTAssertTrue(reloaded.items.isEmpty)
        XCTAssertTrue(reloaded.recentFiles.isEmpty)
    }

    func testRecentFilesCardIsUnique() {
        let store = makeStore()
        let first = store.addRecentFilesCard()
        let second = store.addRecentFilesCard()

        XCTAssertEqual(first.id, second.id)
        XCTAssertEqual(store.items.filter { $0.kind == .recentFiles }.count, 1)
    }

    func testApplicationIsNotAddedToRecentFiles() {
        let store = makeStore()
        store.addFile(url: URL(fileURLWithPath: "/Applications/Example.app"), kind: .application, origin: .manual)

        XCTAssertTrue(store.recentFiles.isEmpty)
        XCTAssertEqual(makeStore().items.first?.kind, .application)
    }

    func testRecentFileCanBeRestoredAfterRemoval() {
        let store = makeStore()
        let file = directory.appendingPathComponent("document.txt")
        store.addFile(url: file, kind: .file, origin: .manual)
        let id = try! XCTUnwrap(store.items.first?.id)

        store.remove(id: id)
        XCTAssertTrue(store.items.isEmpty)
        store.restoreFile(id: id)
        XCTAssertEqual(store.items.first?.id, id)
    }

    func testStateWithoutNewOptionalFieldsStillLoads() throws {
        let id = UUID().uuidString
        let json = """
        {
          "items": [{
            "id": "\(id)",
            "kind": "note",
            "origin": "manual",
            "title": "旧便签",
            "text": "兼容旧数据",
            "createdAt": 0,
            "isPinned": false,
            "isSessionOnly": false
          }],
          "hiddenPaths": []
        }
        """
        try Data(json.utf8).write(to: stateURL)

        let reloaded = makeStore()
        XCTAssertEqual(reloaded.items.first?.text, "兼容旧数据")
        XCTAssertNotNil(reloaded.items.first?.normalizedX)
        XCTAssertNil(reloaded.items.first?.todos)
    }

    func testSecondSaveCreatesBackupOfPreviousRevision() throws {
        let store = makeStore()
        store.addNote(text: "第一版")
        store.addNote(text: "第二版")

        let backupData = try Data(contentsOf: directory.appendingPathComponent("state.bak.json"))
        let backup = try JSONDecoder().decode(ShelfSavedState.self, from: backupData)
        let primaryData = try Data(contentsOf: stateURL)
        let primary = try JSONDecoder().decode(ShelfSavedState.self, from: primaryData)
        XCTAssertEqual(backup.items.map(\.text), ["第一版"])
        XCTAssertEqual(primary.items.count, 2)
        XCTAssertGreaterThan(primary.revision ?? 0, backup.revision ?? 0)
    }

    func testCorruptPrimaryRestoresBackupAndPreservesDamagedFile() throws {
        let store = makeStore()
        store.addNote(text: "安全内容")
        store.addNote(text: "触发备份")
        try Data("{broken".utf8).write(to: stateURL)

        let reloaded = makeStore()
        XCTAssertEqual(reloaded.items.map(\.text), ["安全内容"])
        XCTAssertNotNil(reloaded.storageNotice)
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        XCTAssertTrue(files.contains { $0.lastPathComponent.hasPrefix("state.corrupt-") })

        reloaded.addNote(text: "恢复后新增")
        let finalStore = makeStore()
        XCTAssertEqual(Set(finalStore.items.compactMap(\.text)), Set(["安全内容", "恢复后新增"]))
    }

    func testFutureSchemaIsNeverOverwritten() throws {
        let json = """
        {"schemaVersion":999,"revision":0,"items":[],"hiddenPaths":[]}
        """
        let original = Data(json.utf8)
        try original.write(to: stateURL)

        let store = makeStore()
        XCTAssertNotNil(store.storageNotice)
        store.addNote(text: "不应写入")
        XCTAssertEqual(try Data(contentsOf: stateURL), original)
        XCTAssertTrue(makeStore().items.isEmpty)
    }

    func testMetadataArchiveAndRestorePersistAcrossReload() {
        let store = makeStore()
        let note = store.addNote(text: "分类内容")
        store.updateMetadata(id: note.id, group: " 工作 ", tags: ["重要", " 周报 ", "重要", ""])
        store.archive(id: note.id)

        XCTAssertTrue(store.sortedItems.isEmpty)
        let reloaded = makeStore()
        XCTAssertEqual(reloaded.item(id: note.id)?.group, "工作")
        XCTAssertEqual(reloaded.item(id: note.id)?.tagList, ["周报", "重要"])
        XCTAssertEqual(reloaded.item(id: note.id)?.archived, true)

        reloaded.restore(id: note.id)
        XCTAssertEqual(reloaded.sortedItems.map(\.id), [note.id])
        XCTAssertEqual(makeStore().item(id: note.id)?.archived, false)
    }

    func testGlobalSearchMatchesAllContentAndClassificationFilters() {
        let store = makeStore()
        let note = store.addNote(text: "项目周报")
        store.updateMetadata(id: note.id, group: "工作", tags: ["重要"])
        store.addTodo(todos: [TodoItem(text: "购买牛奶")])
        store.addFile(url: URL(fileURLWithPath: "/tmp/report.pdf"), kind: .file, origin: .manual)

        XCTAssertEqual(store.searchLibrary(query: "重要").map(\.id), [note.id])
        XCTAssertEqual(store.searchLibrary(query: "牛奶").count, 1)
        XCTAssertEqual(store.searchLibrary(query: "report").count, 1)
        XCTAssertEqual(store.searchLibrary(group: "工作").map(\.id), [note.id])
        XCTAssertEqual(store.searchLibrary(group: "").count, 2)
        XCTAssertEqual(store.searchLibrary(tag: "重要").map(\.id), [note.id])
        XCTAssertEqual(store.availableGroups, ["工作"])
        XCTAssertEqual(store.availableTags, ["重要"])
    }

    func testClearUnpinnedKeepsArchivedContent() {
        let store = makeStore()
        let archived = store.addNote(text: "保留归档")
        store.archive(id: archived.id)
        store.addNote(text: "清除挂绳")

        store.clearUnpinned()
        XCTAssertEqual(store.items.map(\.id), [archived.id])
        XCTAssertTrue(store.sortedItems.isEmpty)
    }

    func testNoteDraftPersistsAndClearsAfterAddingNote() {
        let store = makeStore()
        store.updateNoteDraft("未完成的草稿")
        XCTAssertEqual(makeStore().noteDraft, "未完成的草稿")

        store.addNote(text: "正式便签")
        XCTAssertNil(store.noteDraft)
        XCTAssertNil(makeStore().noteDraft)
    }

    func testRemovalMovesToPersistentTrashAndCanRestore() {
        let store = makeStore()
        let note = store.addNote(text: "回收站内容")
        store.remove(id: note.id)
        XCTAssertTrue(store.isDeleted(id: note.id))

        let reloaded = makeStore()
        XCTAssertEqual(reloaded.searchDeleted().map(\.id), [note.id])
        reloaded.restoreDeleted(id: note.id)
        XCTAssertEqual(reloaded.item(id: note.id)?.text, "回收站内容")
        XCTAssertFalse(reloaded.isDeleted(id: note.id))
    }

    func testPermanentDeleteRemovesItemFromTrashAndDisk() {
        let store = makeStore()
        let note = store.addNote(text: "彻底删除")
        store.remove(id: note.id)
        store.deletePermanently(id: note.id)

        XCTAssertFalse(store.isDeleted(id: note.id))
        XCTAssertTrue(makeStore().deletedItems.isEmpty)
    }

    func testReminderDatePersistsAcrossReload() {
        let store = makeStore()
        let note = store.addNote(text: "提醒内容")
        let date = Date().addingTimeInterval(3600)
        store.setReminder(id: note.id, date: date)

        XCTAssertEqual(makeStore().item(id: note.id)?.reminderAt?.timeIntervalSince1970, date.timeIntervalSince1970)
        store.setReminder(id: note.id, date: nil)
        XCTAssertNil(makeStore().item(id: note.id)?.reminderAt)
    }

    func testExportAndImportRestoresCompleteSnapshot() throws {
        let store = makeStore()
        let note = store.addNote(text: "备份内容")
        store.updateMetadata(id: note.id, group: "工作", tags: ["备份"])
        store.updateNoteDraft("备份草稿")
        let backupURL = directory.appendingPathComponent("backup.json")
        try store.exportBackup(to: backupURL)
        store.addNote(text: "不应保留的新内容")
        store.updateNoteDraft("不应保留的草稿")

        try store.importBackup(from: backupURL)
        XCTAssertEqual(store.items.map(\.id), [note.id])
        XCTAssertEqual(store.item(id: note.id)?.group, "工作")
        XCTAssertEqual(store.noteDraft, "备份草稿")
        XCTAssertEqual(makeStore().noteDraft, "备份草稿")
    }

    func testInvalidBackupDoesNotChangeCurrentState() throws {
        let store = makeStore()
        let note = store.addNote(text: "现有内容")
        let backupURL = directory.appendingPathComponent("invalid.json")
        try Data("{invalid".utf8).write(to: backupURL)

        XCTAssertThrowsError(try store.importBackup(from: backupURL))
        XCTAssertEqual(store.items.map(\.id), [note.id])
        XCTAssertEqual(makeStore().item(id: note.id)?.text, "现有内容")
    }

    func testStackMergeCycleMoveSplitAndPersistence() {
        let store = makeStore()
        let first = store.addNote(text: "第一张")
        let second = store.addNote(text: "第二张")
        store.mergeItem(id: second.id, onto: first.id)

        XCTAssertEqual(store.visibleItems.map(\.id), [second.id])
        XCTAssertEqual(store.stackCount(for: second.id), 2)
        store.cycleStack(id: second.id, forward: true)
        XCTAssertEqual(store.visibleItems.map(\.id), [first.id])

        let reloaded = makeStore()
        reloaded.moveItem(id: first.id, toNormalizedX: 0.7)
        XCTAssertEqual(reloaded.item(id: first.id)?.normalizedX, 0.7)
        XCTAssertEqual(reloaded.item(id: second.id)?.normalizedX, 0.7)
        reloaded.revealStackItem(id: second.id)
        XCTAssertEqual(reloaded.visibleItems.map(\.id), [second.id])
        reloaded.splitItem(id: second.id)
        XCTAssertEqual(reloaded.visibleItems.count, 2)
        XCTAssertNil(reloaded.item(id: second.id)?.stackID)
    }

    func testNewStackAlwaysPlacesDraggedCardOnTop() {
        let store = makeStore()
        let dragged = store.addNote(text: "拖入的卡片")
        let target = store.addNote(text: "后加入的底部")
        store.mergeItem(id: dragged.id, onto: target.id)

        XCTAssertEqual(store.visibleItems.map(\.id), [dragged.id])
        XCTAssertEqual(store.stackPage(for: dragged.id), 2)
        XCTAssertEqual(store.stackPage(for: target.id), 1)
    }

    func testSmartOrganizationPreservesManualClassification() {
        let store = makeStore()
        let note = store.addNote(text: "普通灵感")
        store.updateMetadata(id: note.id, group: "人工分组", tags: ["保留"])
        let todo = store.addTodo(todos: [TodoItem(text: "任务")])

        let updated = store.applySmartOrganization()
        XCTAssertEqual(updated, 2)
        XCTAssertEqual(store.item(id: note.id)?.group, "人工分组")
        XCTAssertEqual(Set(store.item(id: note.id)?.tagList ?? []), Set(["保留", "便签"]))
        XCTAssertEqual(store.item(id: todo.id)?.group, "计划")
        XCTAssertEqual(store.item(id: todo.id)?.tagList, ["待办"])
    }

    func testCalendarHistoryUsesOriginalDateAndIncludesTrash() {
        let store = makeStore()
        let today = store.addNote(text: "今天")
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        store.addFile(url: URL(fileURLWithPath: "/tmp/yesterday.txt"), kind: .file, origin: .manual, date: yesterday)
        store.remove(id: today.id)

        let todayItems = store.searchHistory(on: Date())
        XCTAssertEqual(todayItems.map(\.id), [today.id])
        XCTAssertTrue(store.isDeleted(id: today.id))
        XCTAssertEqual(store.searchHistory(on: yesterday).count, 1)
    }

    func testClassificationCreateRenameAndPreserveDeletion() {
        let store = makeStore()
        store.createGroup("项目")
        store.createTag("重要")
        let note = store.addNote(text: "分类迁移")
        store.updateMetadata(id: note.id, group: "项目", tags: ["重要"])

        store.renameGroup("项目", to: "工作")
        store.renameTag("重要", to: "关键")
        XCTAssertEqual(store.item(id: note.id)?.group, "工作")
        XCTAssertEqual(store.item(id: note.id)?.tagList, ["关键"])
        XCTAssertEqual(makeStore().availableGroups, ["工作"])
        XCTAssertEqual(makeStore().availableTags, ["关键"])

        store.deleteGroup("工作", deleteContent: false)
        store.deleteTag("关键", deleteContent: false)
        XCTAssertEqual(store.item(id: note.id)?.text, "分类迁移")
        XCTAssertNil(store.item(id: note.id)?.group)
        XCTAssertEqual(store.item(id: note.id)?.tagList, [])
    }

    func testDeleteClassificationContentMovesActiveItemsToTrash() {
        let store = makeStore()
        let note = store.addNote(text: "待删除分类")
        store.updateMetadata(id: note.id, group: "旧项目", tags: [])
        store.deleteGroup("旧项目", deleteContent: true)

        XCTAssertNil(store.item(id: note.id))
        XCTAssertTrue(store.isDeleted(id: note.id))
        XCTAssertFalse(store.availableGroups.contains("旧项目"))
    }

    private func makeStore() -> ShelfStore {
        ShelfStore(stateURL: stateURL)
    }
}
