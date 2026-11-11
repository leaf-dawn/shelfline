import XCTest
@testable import Shelfline

final class CardPlacementTests: XCTestCase {
    private let canvas: CGFloat = 2400 - CardMetrics.edgeMargin * 2

    func testNewCardsAppendAfterRightmost() {
        let store = ShelfStore(preview: true)
        let first = store.addNote(text: "一")
        let second = store.addNote(text: "二")
        let third = store.addNote(text: "三")
        let positions = [first, second, third].compactMap { store.item(id: $0.id)?.normalizedX }
        XCTAssertEqual(positions.count, 3)
        XCTAssertLessThan(positions[0], positions[1])
        XCTAssertLessThan(positions[1], positions[2])
    }

    func testMixedWidthCardsNeverOverlap() {
        let store = ShelfStore(preview: true)
        _ = store.addNote(text: "便签一")
        _ = store.addTodo(todos: [TodoItem(text: "任务")])
        _ = store.addNote(text: "便签二")
        let container = CardContainerView(store: store)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 900, height: 220))
        scroll.documentView = container
        container.reloadCards()

        let cards = container.subviews.compactMap { $0 as? ShelfCardView }.sorted { $0.frame.midX < $1.frame.midX }
        XCTAssertEqual(cards.count, 3)
        for pair in zip(cards, cards.dropFirst()) {
            let gap = pair.1.frame.minX - pair.0.frame.maxX
            XCTAssertGreaterThanOrEqual(gap, 0, "卡片 \(pair.0.frame) 与 \(pair.1.frame) 重叠")
        }
    }

    func testOverflowFallsBackToFirstFittingGap() {
        let store = ShelfStore(preview: true)
        let left = store.addNote(text: "左侧")
        let right = store.addNote(text: "右侧")
        store.moveItem(id: left.id, toNormalizedX: 0.4)
        store.moveItem(id: right.id, toNormalizedX: 0.95)

        let added = store.addNote(text: "塞入空隙")
        let position = store.item(id: added.id)?.normalizedX ?? -1
        let rightPosition = store.item(id: right.id)?.normalizedX ?? -1
        XCTAssertLessThan(position, rightPosition, "右端放不下时应塞入第一个可容纳的空隙")
    }

    func testFirstCardStartsCentered() {
        let store = ShelfStore(preview: true)
        let note = store.addNote(text: "第一张")
        XCTAssertEqual(store.item(id: note.id)?.normalizedX ?? -1, 0.5, accuracy: 0.001)
    }
}
