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

    func testTodoCardGrowsWithItems() {
        let (store, container) = makeContainer()
        let todo = store.addTodo(todos: (0..<5).map { TodoItem(text: "任务 \($0)") })
        container.reloadCards()
        let card = cardView(for: todo.id, in: container)

        XCTAssertGreaterThan(card.frame.height, CardMetrics.height)
        XCTAssertEqual(card.frame.height, CardMetrics.todoHeight(for: 5), accuracy: 0.001)
    }

    func testTodoCardHeightStopsAtMaximum() {
        let (store, container) = makeContainer()
        let todo = store.addTodo(todos: (0..<20).map { TodoItem(text: "任务 \($0)") })
        container.reloadCards()
        let card = cardView(for: todo.id, in: container)

        XCTAssertEqual(card.frame.height, CardMetrics.todoMaxHeight, accuracy: 0.001)
    }

    func testCardsNoLongerHaveCopyButton() {
        let (store, container) = makeContainer()
        let note = store.addNote(text: "便签")
        container.reloadCards()
        let card = cardView(for: note.id, in: container)

        let copyButton = card.subviews.compactMap { $0 as? NSButton }.first { $0.toolTip == "复制内容" }
        XCTAssertNil(copyButton)
    }

    func testProgressCountsCompletedTodos() {
        let (store, container) = makeContainer()
        let todo = store.addTodo(todos: [
            TodoItem(text: "完成的任务", isCompleted: true),
            TodoItem(text: "未完成的任务")
        ])
        container.reloadCards()
        let card = cardView(for: todo.id, in: container)

        XCTAssertEqual(card.todoProgressFraction, 0.5, accuracy: 0.001)
        card.toggleTodo(at: 1)
        XCTAssertEqual(card.todoProgressFraction, 1, accuracy: 0.001)
        XCTAssertEqual(store.item(id: todo.id)?.todos?.filter(\.isCompleted).count, 2)
    }

    func testSetDueDatePersists() {
        let (store, container) = makeContainer()
        let todo = store.addTodo(todos: [TodoItem(text: "交周报")])
        container.reloadCards()
        let card = cardView(for: todo.id, in: container)
        let due = Calendar.current.startOfDay(for: Date())

        card.setTodoDue(at: 0, date: due)

        XCTAssertEqual(store.item(id: todo.id)?.todos?[0].dueDate, due)
        card.setTodoDue(at: 0, date: nil)
        XCTAssertNil(store.item(id: todo.id)?.todos?[0].dueDate)
    }

    func testEnterInsertsNextTodoAndKeepsEditing() {
        let (store, container) = makeContainer()
        let todo = store.addTodo(todos: [TodoItem(text: "第一项")])
        container.reloadCards()
        let card = cardView(for: todo.id, in: container)

        card.beginTodoEdit(at: 0)
        card.todoEditField?.stringValue = "第一项"
        card.commitTodoEdit(insertNext: true)

        XCTAssertEqual(store.item(id: todo.id)?.todos?.count, 2)
        XCTAssertEqual(store.item(id: todo.id)?.todos?[1].text, "")
        XCTAssertEqual(card.editingTodoIndex, 1)
        XCTAssertNotNil(card.todoEditField)
    }

    func testEnterKeepsInsertingPastVisibleRowLimit() {
        let (store, container) = makeContainer()
        let todo = store.addTodo(todos: (0..<3).map { TodoItem(text: "任务 \($0)") })
        container.reloadCards()
        let card = cardView(for: todo.id, in: container)

        card.beginTodoEdit(at: 2)
        card.todoEditField?.stringValue = "任务 2"
        card.commitTodoEdit(insertNext: true)

        XCTAssertEqual(store.item(id: todo.id)?.todos?.count, 4)
        XCTAssertEqual(card.editingTodoIndex, 3)
    }

    func testMovingTodoRowReordersStore() {
        let (store, container) = makeContainer()
        let todo = store.addTodo(todos: [
            TodoItem(text: "A"),
            TodoItem(text: "B"),
            TodoItem(text: "C")
        ])
        container.reloadCards()
        let card = cardView(for: todo.id, in: container)

        card.moveTodoRow(from: 0, to: 2)
        XCTAssertEqual(store.item(id: todo.id)?.todos?.map(\.text), ["B", "C", "A"])

        card.moveTodoRow(from: 2, to: 0)
        XCTAssertEqual(store.item(id: todo.id)?.todos?.map(\.text), ["A", "B", "C"])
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
