import XCTest
@testable import Shelfline

final class CardFilterTests: XCTestCase {
    func testEmptyFilterMatchesEverything() {
        let filter = CardFilter()
        XCTAssertFalse(filter.isActive)
        XCTAssertTrue(filter.matches(.note(text: "任意内容")))
    }

    func testMatchesTextTitleAndBody() {
        var filter = CardFilter(text: "灵感")
        let note = ShelfItem.note(text: "灵感：做一个更好的晾衣绳")
        XCTAssertTrue(filter.isActive)
        XCTAssertTrue(filter.matches(note))

        filter.text = "晾衣绳"
        XCTAssertTrue(filter.matches(note))

        filter.text = "不存在的关键词"
        XCTAssertFalse(filter.matches(note))
    }

    func testMatchesPathAndFilename() {
        var item = ShelfItem.file(url: URL(fileURLWithPath: "/tmp/Report.pdf"), kind: .file, origin: .manual, date: Date())
        item.title = "Report.pdf"
        XCTAssertTrue(CardFilter(text: "report").matches(item))
        XCTAssertTrue(CardFilter(text: "/tmp/").matches(item))
    }

    func testMatchesTagsGroupsAndTodos() {
        var item = ShelfItem.note(text: "购物清单")
        item.group = "个人"
        item.tags = ["周末", "家务"]
        item.todos = [TodoItem(text: "买牛奶"), TodoItem(text: "取快递", isCompleted: true)]

        XCTAssertTrue(CardFilter(text: "家务").matches(item))
        XCTAssertTrue(CardFilter(text: "个人").matches(item))
        XCTAssertTrue(CardFilter(text: "取快递").matches(item))
        XCTAssertFalse(CardFilter(text: "工作").matches(item))
    }

    func testKindFilter() {
        var filter = CardFilter()
        filter.kinds = [.todo]
        XCTAssertTrue(filter.matches(.note(text: "").withKind(.todo)))
        XCTAssertFalse(filter.matches(.note(text: "只是便签")))
    }
}

private extension ShelfItem {
    func withKind(_ kind: ShelfItemKind) -> ShelfItem {
        var copy = self
        copy.kind = kind
        return copy
    }
}
