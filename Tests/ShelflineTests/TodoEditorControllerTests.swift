import AppKit
import XCTest
@testable import Shelfline

final class TodoEditorControllerTests: XCTestCase {
    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
    }

    func testAddAndRemoveButtonsUpdateTodosAndSave() throws {
        var saved: [[TodoItem]] = []
        let controller = TodoEditorController { saved.append($0) }
        let add = try XCTUnwrap(button(title: "添加任务", in: controller.panel))
        let remove = try XCTUnwrap(button(title: "删除选中", in: controller.panel))

        add.performClick(nil)
        XCTAssertEqual(saved.last?.count, 1)
        XCTAssertEqual(controller.numberOfRows(in: tableView(in: controller.panel)), 1)

        remove.performClick(nil)
        XCTAssertEqual(saved.last?.count, 0)
        XCTAssertEqual(controller.numberOfRows(in: tableView(in: controller.panel)), 0)
        controller.panel.close()
    }

    func testCheckboxSavesCompletionState() throws {
        var saved: [[TodoItem]] = []
        let controller = TodoEditorController(todos: [TodoItem(text: "任务")]) { saved.append($0) }
        let table = tableView(in: controller.panel)
        let cell = try XCTUnwrap(controller.tableView(table, viewFor: nil, row: 0))
        let checkbox = try XCTUnwrap(cell.subviews.compactMap { $0 as? NSButton }.first)

        checkbox.performClick(nil)
        XCTAssertEqual(saved.last?.first?.isCompleted, true)
        controller.panel.close()
    }

    private func button(title: String, in panel: NSPanel) -> NSButton? {
        panel.contentView?.subviews.compactMap { $0 as? NSButton }.first { $0.title == title }
    }

    private func tableView(in panel: NSPanel) -> NSTableView {
        guard let table = panel.contentView?.subviews.compactMap({ $0 as? NSScrollView }).first?.documentView as? NSTableView else {
            XCTFail("找不到待办表格")
            fatalError("missing table")
        }
        return table
    }
}
