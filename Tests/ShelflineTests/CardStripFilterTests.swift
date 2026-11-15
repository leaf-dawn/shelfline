import AppKit
import XCTest
@testable import Shelfline

final class CardStripFilterTests: XCTestCase {
    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
    }

    func testChipsCoverCoreKindsAndFilterTheContainer() {
        let store = ShelfStore(preview: true)
        _ = store.addNote(text: "只是便签")
        _ = store.addTodo(todos: [TodoItem(text: "待办")])

        let strip = CardStripView(store: store)
        strip.frame = NSRect(x: 0, y: 0, width: 900, height: 220)
        strip.layoutSubtreeIfNeeded()

        XCTAssertEqual(strip.filterChipTitles, ["全部", "便签", "待办", "文件", "应用", "链接"])
        XCTAssertTrue(strip.isShowingChips)

        strip.selectFilterChip(at: 2)
        XCTAssertEqual(strip.activeFilter.kinds, [.todo])

        strip.selectFilterChip(at: 3)
        XCTAssertEqual(strip.activeFilter.kinds, [.file, .folder, .image])

        strip.selectFilterChip(at: 0)
        XCTAssertEqual(strip.activeFilter.kinds, [])
    }

    func testSearchModeHidesChipsAndKeepsKindSelectionWhileTyping() {
        let store = ShelfStore(preview: true)
        let strip = CardStripView(store: store)
        strip.frame = NSRect(x: 0, y: 0, width: 900, height: 220)
        strip.layoutSubtreeIfNeeded()

        strip.selectFilterChip(at: 1)
        strip.beginFilter()
        XCTAssertFalse(strip.isShowingChips)

        strip.endFilter(reset: false)
        XCTAssertTrue(strip.isShowingChips)
        XCTAssertEqual(strip.activeFilter.kinds, [.note])

        strip.beginFilter()
        strip.endFilter()
        XCTAssertEqual(strip.activeFilter.kinds, [])
    }
}
