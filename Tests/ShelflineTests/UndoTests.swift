import XCTest
@testable import Shelfline

final class UndoTests: XCTestCase {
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

    func testUndoRestoresRemovedItem() {
        let store = makeStore()
        let note = store.addNote(text: "撤销我")
        store.remove(id: note.id)
        XCTAssertNil(store.item(id: note.id))
        XCTAssertEqual(store.deletedItems.count, 1)

        store.undo()

        XCTAssertEqual(store.item(id: note.id)?.text, "撤销我")
        XCTAssertTrue(store.deletedItems.isEmpty)
    }

    func testUndoRestoresPosition() {
        let store = makeStore()
        let note = store.addNote(text: "位置")
        let originalX = try! XCTUnwrap(store.item(id: note.id)?.normalizedX)

        store.moveItem(id: note.id, toNormalizedX: 0.82)
        store.undo()

        XCTAssertEqual(store.item(id: note.id)?.normalizedX ?? -1, originalX, accuracy: 0.0001)
    }

    func testUndoRestoresArchive() {
        let store = makeStore()
        let note = store.addNote(text: "归档")
        store.archive(id: note.id)
        XCTAssertEqual(store.item(id: note.id)?.archived, true)

        store.undo()

        XCTAssertEqual(store.item(id: note.id)?.archived, false)
    }

    func testRedoReappliesChange() {
        let store = makeStore()
        let note = store.addNote(text: "重做")
        store.remove(id: note.id)
        store.undo()
        XCTAssertNotNil(store.item(id: note.id))

        store.redo()

        XCTAssertNil(store.item(id: note.id))
    }

    func testUndoOrderMatchesOperations() {
        let store = makeStore()
        let note = store.addNote(text: "顺序")
        store.moveItem(id: note.id, toNormalizedX: 0.2)
        store.moveItem(id: note.id, toNormalizedX: 0.9)

        store.undo()
        XCTAssertEqual(store.item(id: note.id)?.normalizedX ?? -1, 0.2, accuracy: 0.0001)

        store.undo()
        XCTAssertNotEqual(store.item(id: note.id)?.normalizedX ?? -1, 0.2, accuracy: 0.0001)
    }

    func testUndoDoesNotGrowWithoutCommit() {
        let store = makeStore()
        XCTAssertFalse(store.canUndo)
        store.moveItem(id: UUID(), toNormalizedX: 0.3)
        XCTAssertFalse(store.canUndo)
    }

    func testRedoStackClearsAfterNewChange() {
        let store = makeStore()
        let note = store.addNote(text: "分支")
        store.moveItem(id: note.id, toNormalizedX: 0.3)
        store.undo()
        XCTAssertTrue(store.canRedo)

        store.moveItem(id: note.id, toNormalizedX: 0.6)

        XCTAssertFalse(store.canRedo)
    }

    private func makeStore() -> ShelfStore {
        ShelfStore(stateURL: stateURL)
    }
}
