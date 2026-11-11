import AppKit
import XCTest
@testable import Shelfline

final class TodoCardTests: XCTestCase {
    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
    }

    func testTodoCardIsWiderThanDefaultCard() {
        let (store, container) = makeContainer()
        _ = store.addTodo(todos: [TodoItem(text: "任务")])
        let note = store.addNote(text: "便签")
        container.reloadCards()

        let todoCard = cardView(for: store.visibleItems.first(where: { $0.kind == .todo })!.id, in: container)
        let noteCard = cardView(for: note.id, in: container)
        XCTAssertEqual(todoCard.frame.width, CardMetrics.todoSize.width, accuracy: 0.001)
        XCTAssertEqual(noteCard.frame.width, CardMetrics.noteSize.width, accuracy: 0.001)
        XCTAssertEqual(todoCard.frame.height, CardMetrics.height, accuracy: 0.001)
    }

    func testToggleTodoUpdatesStoreAndRebuildsRows() {
        let (store, container) = makeContainer()
        let todo = store.addTodo(todos: [TodoItem(text: "未完成任务"), TodoItem(text: "已完成任务", isCompleted: true)])
        container.reloadCards()
        let card = cardView(for: todo.id, in: container)

        card.toggleTodo(at: 0)

        XCTAssertEqual(store.item(id: todo.id)?.todos?[0].isCompleted, true)
        XCTAssertEqual(store.item(id: todo.id)?.todos?[1].isCompleted, true)
    }

    func testAddTodoRowAppendsAndStartsInlineEdit() {
        let (store, container) = makeContainer()
        let todo = store.addTodo(todos: [TodoItem(text: "已有任务")])
        container.reloadCards()
        let card = cardView(for: todo.id, in: container)

        card.addTodoRow()

        XCTAssertEqual(store.item(id: todo.id)?.todos?.count, 2)
        XCTAssertEqual(card.editingTodoIndex, 1)
        XCTAssertNotNil(card.todoEditField)
    }

    func testCommitInlineEditSavesText() {
        let (store, container) = makeContainer()
        let todo = store.addTodo(todos: [TodoItem(text: "旧文字")])
        container.reloadCards()
        let card = cardView(for: todo.id, in: container)

        card.beginTodoEdit(at: 0)
        card.todoEditField?.stringValue = "新文字"
        card.commitTodoEdit()

        XCTAssertEqual(store.item(id: todo.id)?.todos?[0].text, "新文字")
        XCTAssertNil(card.editingTodoIndex)
        XCTAssertNil(card.todoEditField)
    }

    func testCommitEmptyTextRemovesTodo() {
        let (store, container) = makeContainer()
        let todo = store.addTodo(todos: [TodoItem(text: "会被清空")])
        container.reloadCards()
        let card = cardView(for: todo.id, in: container)

        card.beginTodoEdit(at: 0)
        card.todoEditField?.stringValue = "  "
        card.commitTodoEdit()

        XCTAssertEqual(store.item(id: todo.id)?.todos?.count, 0)
    }

    func testCancelInlineEditDropsNewEmptyTodo() {
        let (store, container) = makeContainer()
        let todo = store.addTodo(todos: [TodoItem(text: "保留")])
        container.reloadCards()
        let card = cardView(for: todo.id, in: container)

        card.addTodoRow()
        card.cancelTodoEdit()

        XCTAssertEqual(store.item(id: todo.id)?.todos?.count, 1)
        XCTAssertEqual(store.item(id: todo.id)?.todos?[0].text, "保留")
        XCTAssertNil(card.editingTodoIndex)
    }

    func testOverflowShowsSummaryRow() {
        let (store, container) = makeContainer()
        let todo = store.addTodo(todos: (0..<5).map { TodoItem(text: "任务 \($0)") })
        container.reloadCards()
        let card = cardView(for: todo.id, in: container)

        XCTAssertTrue(card.hasOverflowTodoRow, "超过上限时应显示汇总行")
    }

    func testCardsNoLongerHaveCopyButton() {
        let (store, container) = makeContainer()
        let note = store.addNote(text: "便签")
        container.reloadCards()
        let card = cardView(for: note.id, in: container)

        let copyButton = card.subviews.compactMap { $0 as? NSButton }.first { $0.toolTip == "复制内容" }
        XCTAssertNil(copyButton)
    }

    private func makeContainer() -> (ShelfStore, CardContainerView) {
        let store = ShelfStore(preview: true)
        let container = CardContainerView(store: store)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 900, height: 220))
        scroll.documentView = container
        container.reloadCards()
        return (store, container)
    }

    private func cardView(for id: ShelfItem.ID, in container: CardContainerView) -> ShelfCardView {
        guard let card = container.subviews.compactMap({ $0 as? ShelfCardView }).first(where: { $0.shelfItemID == id }) else {
            XCTFail("找不到卡片 \(id)")
            fatalError("missing card")
        }
        return card
    }
}
