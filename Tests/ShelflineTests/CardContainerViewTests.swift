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
            scroll.frame = NSRect(x: 0, y: 0, width: 900, height: container.bounds.height)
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
        let expected = Double((targetCenter - CardMetrics.edgeMargin) / (container.bounds.width - CardMetrics.edgeMargin * 2))
        XCTAssertEqual(store.item(id: note.id)?.normalizedX ?? -1, expected, accuracy: 0.0001)
    }

    func testDroppingExactlyOnAnotherCardWithMergeEnabledMergesStack() {
        let (store, container, _) = makeContainer()
        let first = store.addNote(text: "底部")
        container.reloadCards()
        let second = store.addNote(text: "顶部")
        container.reloadCards()
        let firstCard = cardView(for: first.id, in: container)
        let secondCard = cardView(for: second.id, in: container)

        container.beginReorder(id: second.id, at: NSPoint(x: secondCard.frame.midX, y: 100), allowsMerge: true)
        container.updateReorder(id: second.id, at: NSPoint(x: firstCard.frame.midX, y: 100), allowsMerge: true)
        container.finishReorder(id: second.id, merge: true)

        XCTAssertEqual(store.visibleItems.count, 1)
        XCTAssertEqual(store.stackCount(for: second.id), 2)
        XCTAssertEqual(store.item(id: first.id)?.stackID, store.item(id: second.id)?.stackID)
    }

    func testDroppingOnAnotherCardWithoutMergeEnabledKeepsCardsSeparate() {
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

        XCTAssertEqual(store.visibleItems.count, 2)
        XCTAssertNil(store.item(id: second.id)?.stackID)
    }

    func testNewCardButtonStaysVisibleInNarrowPanel() {
        let strip = CardStripView(store: ShelfStore(preview: true))
        strip.frame = NSRect(x: 0, y: 0, width: 640, height: 220)
        strip.layout()

        let button = strip.subviews.compactMap { $0 as? NSButton }.first { $0.title == "+" }
        XCTAssertNotNil(button)
        XCTAssertTrue(strip.bounds.contains(button!.frame))
    }

    func testNoteCardGrowsPanelAndKeepsAllCardsHanging() {
        let (store, container, _) = makeContainer()
        let todo = store.addTodo(todos: [TodoItem(text: "任务")])
        container.reloadCards()
        XCTAssertEqual(container.bounds.height, CardMetrics.panelHeight, accuracy: 0.001)

        let note = store.addNote(text: "大卡片")
        container.reloadCards()

        let expectedHeight = CardMetrics.panelHeight(forCardHeight: CardMetrics.noteSize.height)
        XCTAssertEqual(container.bounds.height, expectedHeight, accuracy: 0.001)
        let noteCard = cardView(for: note.id, in: container)
        let todoCard = cardView(for: todo.id, in: container)
        XCTAssertEqual(noteCard.frame.maxY, expectedHeight - CardMetrics.cardTopOffsetFromTop, accuracy: 0.001)
        XCTAssertEqual(todoCard.frame.maxY, expectedHeight - CardMetrics.cardTopOffsetFromTop, accuracy: 0.001)
        XCTAssertEqual(noteCard.frame.minY, CardMetrics.cardBottomPadding, accuracy: 0.001)
    }

    func testRemovingTallCardShrinksPanelBack() {
        let (store, container, _) = makeContainer()
        let note = store.addNote(text: "临时卡片")
        container.reloadCards()
        XCTAssertEqual(container.bounds.height, CardMetrics.panelHeight(forCardHeight: CardMetrics.noteSize.height), accuracy: 0.001)

        store.remove(id: note.id)
        container.reloadCards()

        XCTAssertEqual(container.bounds.height, CardMetrics.panelHeight, accuracy: 0.001)
    }

    func testCommittingInlineEditorSavesText() {
        let (store, container, _) = makeContainer()
        let note = store.addNote(text: "旧内容")
        container.reloadCards()
        let card = cardView(for: note.id, in: container)
        card.beginNoteEditing()

        guard let textView = card.subviews
            .compactMap({ ($0 as? NSScrollView)?.documentView as? NSTextView })
            .first else {
            XCTFail("找不到内联编辑器")
            return
        }
        textView.string = "新的便签内容"
        guard let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: .command,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "\r",
            charactersIgnoringModifiers: "\r",
            isARepeat: false,
            keyCode: 36
        ) else {
            XCTFail("无法合成回车事件")
            return
        }
        textView.keyDown(with: event)

        XCTAssertEqual(store.item(id: note.id)?.text, "新的便签内容")
        XCTAssertTrue(card.subviews.allSatisfy { !($0 is NSScrollView) }, "收起后不应残留编辑器")
    }

    func testEscapeCancelsInlineEditingWithoutChangingText() {
        let (store, container, _) = makeContainer()
        let note = store.addNote(text: "保留原文")
        container.reloadCards()
        let card = cardView(for: note.id, in: container)
        card.beginNoteEditing()

        guard let textView = card.subviews
            .compactMap({ ($0 as? NSScrollView)?.documentView as? NSTextView })
            .first else {
            XCTFail("找不到内联编辑器")
            return
        }
        textView.string = "不应保存的内容"
        guard let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "\u{1b}",
            charactersIgnoringModifiers: "\u{1b}",
            isARepeat: false,
            keyCode: 53
        ) else {
            XCTFail("无法合成 esc 事件")
            return
        }
        textView.keyDown(with: event)

        XCTAssertEqual(store.item(id: note.id)?.text, "保留原文")
        XCTAssertTrue(card.subviews.allSatisfy { !($0 is NSScrollView) }, "取消后不应残留编辑器")
    }

    func testCancellingEmptyNewNoteRemovesCard() {
        let (store, container, _) = makeContainer()
        let note = store.addNote(text: "")
        container.reloadCards()
        let card = cardView(for: note.id, in: container)
        card.beginNoteEditing()

        guard let textView = card.subviews
            .compactMap({ ($0 as? NSScrollView)?.documentView as? NSTextView })
            .first else {
            XCTFail("找不到内联编辑器")
            return
        }
        guard let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "\u{1b}",
            charactersIgnoringModifiers: "\u{1b}",
            isARepeat: false,
            keyCode: 53
        ) else {
            XCTFail("无法合成 esc 事件")
            return
        }
        textView.keyDown(with: event)

        XCTAssertNil(store.item(id: note.id), "新建的空便签取消后不应留下空卡片")
    }

    func testNoteCardUsesWideSize() {
        let (store, container, _) = makeContainer()
        let note = store.addNote(text: "宽卡片")
        container.reloadCards()
        let card = cardView(for: note.id, in: container)
        XCTAssertEqual(card.frame.width, CardMetrics.noteSize.width, accuracy: 0.001)
        XCTAssertEqual(card.frame.height, CardMetrics.noteSize.height, accuracy: 0.001)
    }

    func testLongNoteCardGrowsToFitContent() {
        let (store, container, _) = makeContainer()
        let text = (1...14).map { "第 \($0) 行便签内容" }.joined(separator: "\n")
        let note = store.addNote(text: text)
        container.reloadCards()
        let card = cardView(for: note.id, in: container)
        let expected = CardMetrics.size(for: note).height
        XCTAssertGreaterThan(expected, CardMetrics.noteSize.height)
        XCTAssertEqual(card.frame.height, expected, accuracy: 0.001)
        XCTAssertEqual(container.bounds.height, CardMetrics.panelHeight(forCardHeight: expected), accuracy: 0.001)
    }

    func testDraggingTallCardKeepsItsVerticalPosition() {
        let (store, container, _) = makeContainer()
        let note = store.addNote(text: "拖动时保持高度")
        container.reloadCards()
        let card = cardView(for: note.id, in: container)
        let originalY = card.frame.minY

        container.beginReorder(id: note.id, at: NSPoint(x: card.frame.midX, y: 100))
        container.updateReorder(id: note.id, at: NSPoint(x: card.frame.midX + 240, y: 100))

        XCTAssertEqual(card.frame.minY, originalY, accuracy: 0.001, "拖拽中高卡片不应上下跳动")
        XCTAssertEqual(card.frame.height, CardMetrics.noteSize.height, accuracy: 0.001)
        container.cancelReorder()
    }

    func testFilterDimsNonMatchingCardsWithoutRemovingThem() {
        let (store, container, _) = makeContainer()
        let alpha = store.addNote(text: "阿尔法计划")
        let beta = store.addNote(text: "贝塔计划")
        container.reloadCards()

        container.filter = CardFilter(text: "阿尔法")

        XCTAssertEqual(container.subviews.compactMap { $0 as? ShelfCardView }.count, 2, "筛选不应移除卡片")
        XCTAssertEqual(cardView(for: alpha.id, in: container).alphaValue, 1, accuracy: 0.001)
        XCTAssertEqual(cardView(for: beta.id, in: container).alphaValue, 0.26, accuracy: 0.001)

        container.filter = CardFilter()
        XCTAssertEqual(cardView(for: beta.id, in: container).alphaValue, 1, accuracy: 0.001)
    }

    func testKeyboardSelectionWalksMatchedCardsOnly() {
        let (store, container, _) = makeContainer()
        let first = store.addNote(text: "匹配 一")
        let second = store.addNote(text: "匹配 二")
        _ = store.addNote(text: "无关")
        container.reloadCards()
        container.filter = CardFilter(text: "匹配")

        XCTAssertTrue(container.selectNext(forward: true))
        XCTAssertEqual(container.selectedID, first.id)
        XCTAssertTrue(container.selectNext(forward: true))
        XCTAssertEqual(container.selectedID, second.id)
        XCTAssertTrue(container.selectNext(forward: true))
        XCTAssertEqual(container.selectedID, first.id, "选中应循环回第一张匹配卡片")
        XCTAssertTrue(container.selectNext(forward: false))
        XCTAssertEqual(container.selectedID, second.id)
    }

    func testClearingSelectionRemovesHighlight() {
        let (store, container, _) = makeContainer()
        let note = store.addNote(text: "被选中")
        container.reloadCards()
        container.selectNext(forward: true)
        XCTAssertEqual(container.selectedID, note.id)

        container.selectItem(id: nil)
        XCTAssertNil(container.selectedID)
    }

    func testReloadSettlesOverlappingCardsWithoutOverlap() {
        let (store, container, _) = makeContainer()
        let first = store.addNote(text: "一")
        let second = store.addNote(text: "二")
        let third = store.addNote(text: "三")
        store.setNormalizedPositions([first.id: 0.4, second.id: 0.4, third.id: 0.4])

        container.reloadCards()

        assertNoOverlap(in: container, minimumGap: DesignTokens.Spacing.cardGap)
    }

    func testDraggingCardPushesNeighbourAside() {
        let (store, container, _) = makeContainer()
        let first = store.addNote(text: "左")
        let second = store.addNote(text: "右")
        container.reloadCards()
        let left = cardView(for: first.id, in: container)
        let right = cardView(for: second.id, in: container)
        let originalRightMidX = right.frame.midX

        container.beginReorder(id: first.id, at: NSPoint(x: left.frame.midX, y: 100))
        container.updateReorder(id: first.id, at: NSPoint(x: originalRightMidX - 90, y: 100))

        XCTAssertGreaterThan(right.frame.midX, originalRightMidX, "拖拽中的卡片应推开右侧邻居")
        assertNoOverlap(in: container, minimumGap: DesignTokens.Spacing.cardGap)
    }

    func testDraggingBackLetsPushedNeighbourSpringHome() {
        let (store, container, _) = makeContainer()
        let first = store.addNote(text: "左")
        let second = store.addNote(text: "右")
        container.reloadCards()
        let left = cardView(for: first.id, in: container)
        let right = cardView(for: second.id, in: container)
        let originalRightMidX = right.frame.midX
        let originalLeftMidX = left.frame.midX

        container.beginReorder(id: first.id, at: NSPoint(x: left.frame.midX, y: 100))
        container.updateReorder(id: first.id, at: NSPoint(x: originalLeftMidX + 120, y: 100))
        XCTAssertGreaterThan(right.frame.midX, originalRightMidX, "推近时应推开邻居")

        container.updateReorder(id: first.id, at: NSPoint(x: originalLeftMidX, y: 100))
        XCTAssertEqual(right.frame.midX, originalRightMidX, accuracy: 0.5, "拖回原位后邻居应弹回")
        assertNoOverlap(in: container, minimumGap: DesignTokens.Spacing.cardGap)
    }

    func testFinishingDragSettlesAndPersistsPositions() {
        let (store, container, _) = makeContainer()
        let first = store.addNote(text: "左")
        let second = store.addNote(text: "右")
        container.reloadCards()
        let left = cardView(for: first.id, in: container)
        let right = cardView(for: second.id, in: container)

        container.beginReorder(id: first.id, at: NSPoint(x: left.frame.midX, y: 100))
        container.updateReorder(id: first.id, at: NSPoint(x: right.frame.midX + 120, y: 100))
        container.finishReorder(id: first.id)

        assertNoOverlap(in: container, minimumGap: DesignTokens.Spacing.cardGap)
        let width = container.bounds.width - CardMetrics.edgeMargin * 2
        for item in store.visibleItems {
            let card = cardView(for: item.id, in: container)
            let expected = CardMetrics.edgeMargin + CGFloat(item.normalizedX ?? 0) * width
            XCTAssertEqual(card.frame.midX, expected, accuracy: 0.5, "松手后应持久化整理后的位置")
        }
    }

    private func assertNoOverlap(
        in container: CardContainerView,
        minimumGap: CGFloat,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let cards = container.subviews
            .compactMap { $0 as? ShelfCardView }
            .sorted { $0.frame.midX < $1.frame.midX }
        for pair in zip(cards, cards.dropFirst()) {
            let gap = pair.1.frame.minX - pair.0.frame.maxX
            XCTAssertGreaterThanOrEqual(
                gap,
                minimumGap - 0.01,
                "卡片 \(pair.0.frame) 与 \(pair.1.frame) 间距不足 \(minimumGap)",
                file: file,
                line: line
            )
        }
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
