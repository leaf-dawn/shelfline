import AppKit
import XCTest
@testable import Shelfline

final class CardContainerViewTests: XCTestCase {
    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
    }

    func testEveryAddedCardIsRevealedInsideNarrowViewport() {
        let (store, container, scroll) = makeContainer()
        for index in 0..<5 {
            let note = store.addNote(text: "卡片 \(index)")
            container.reloadCards()
            let card = cardView(for: note.id, in: container)
            XCTAssertTrue(scroll.contentView.bounds.contains(card.frame), "新增卡片 \(index) 应完整位于可视区域")
        }
    }

    func testFreeDragPreservesGrabOffsetAndStoresExactPosition() {
        let (store, container, _) = makeContainer()
        let note = store.addNote(text: "自由拖拽")
        container.reloadCards()
        let card = cardView(for: note.id, in: container)
        let grabOffset: CGFloat = 23
        let targetCenter: CGFloat = 1730

        container.beginReorder(id: note.id, at: NSPoint(x: card.frame.midX + grabOffset, y: 100))
        container.updateReorder(id: note.id, at: NSPoint(x: targetCenter + grabOffset, y: 100))
        container.finishReorder(id: note.id)

        XCTAssertEqual(card.frame.midX, targetCenter, accuracy: 0.001)
        let expected = Double((targetCenter - 94) / (container.bounds.width - 188))
        XCTAssertEqual(store.item(id: note.id)?.normalizedX ?? -1, expected, accuracy: 0.0001)
    }

    func testDroppingExactlyOnAnotherCardMergesStack() {
        let (store, container, _) = makeContainer()
        let first = store.addNote(text: "底部")
        container.reloadCards()
        let second = store.addNote(text: "顶部")
        container.reloadCards()
        let firstCard = cardView(for: first.id, in: container)
        let secondCard = cardView(for: second.id, in: container)

        container.beginReorder(id: second.id, at: NSPoint(x: secondCard.frame.midX, y: 100))
        container.updateReorder(id: second.id, at: NSPoint(x: firstCard.frame.midX, y: 100))
        container.finishReorder(id: second.id)

        XCTAssertEqual(store.visibleItems.count, 1)
        XCTAssertEqual(store.stackCount(for: second.id), 2)
        XCTAssertEqual(store.item(id: first.id)?.stackID, store.item(id: second.id)?.stackID)
    }

    private func makeContainer() -> (ShelfStore, CardContainerView, NSScrollView) {
        let store = ShelfStore(preview: true)
        let container = CardContainerView(store: store)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 900, height: 220))
        scroll.documentView = container
        container.reloadCards()
        return (store, container, scroll)
    }

    private func cardView(for id: ShelfItem.ID, in container: CardContainerView) -> ShelfCardView {
        guard let card = container.subviews.compactMap({ $0 as? ShelfCardView }).first(where: { $0.shelfItemID == id }) else {
            XCTFail("找不到卡片 \(id)")
            fatalError("missing card")
        }
        return card
    }
}
