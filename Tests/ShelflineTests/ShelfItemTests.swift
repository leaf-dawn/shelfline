import XCTest
@testable import Shelfline

final class ShelfItemTests: XCTestCase {
    func testTodoTextIncludesCompletionStateAndSkipsEmptyTasks() {
        let item = ShelfItem.todo(todos: [
            TodoItem(text: "未完成任务"),
            TodoItem(text: "已完成任务", isCompleted: true),
            TodoItem(text: "   ")
        ])

        XCTAssertEqual(item.todoText, "☐ 未完成任务\n☑ 已完成任务")
    }

    func testNoteTitleUsesFirstLineAndLengthLimit() {
        let text = String(repeating: "很长的标题", count: 20) + "\n第二行"
        let item = ShelfItem.note(text: text)

        XCTAssertEqual(item.title.count, 40)
        XCTAssertFalse(item.title.contains("第二行"))
    }
}
