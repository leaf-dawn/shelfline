import XCTest
@testable import Shelfline

final class CardLayoutEngineTests: XCTestCase {
    private func box(_ id: String, width: CGFloat = 100, center: CGFloat) -> CardLayoutEngine.Box {
        CardLayoutEngine.Box(id: UUID(uuidString: id)!, width: width, center: center)
    }

    // 00000000-0000-0000-0000-00000000000A / B / C
    private let a = "00000000-0000-0000-0000-00000000000A"
    private let b = "00000000-0000-0000-0000-00000000000B"
    private let c = "00000000-0000-0000-0000-00000000000C"
    private let gap: CGFloat = 16

    func testRequiredWidthAddsWidthsAndGaps() {
        let boxes = [box(a, center: 0), box(b, width: 150, center: 0), box(c, center: 0)]
        XCTAssertEqual(CardLayoutEngine.requiredWidth(boxes, gap: gap), 100 + 150 + 100 + 32)
        XCTAssertEqual(CardLayoutEngine.requiredWidth([], gap: gap), 0)
    }

    func testSettledRemovesOverlapAndKeepsOrder() {
        let boxes = [box(a, center: 100), box(b, center: 120)]
        let centers = CardLayoutEngine.settled(boxes, within: 0...600, gap: gap)
        XCTAssertEqual(centers[UUID(uuidString: b)!]!, 216, accuracy: 0.001)
        XCTAssertEqual(centers[UUID(uuidString: a)!]!, 100, accuracy: 0.001)
    }

    func testSettledLeavesCompliantLayoutUntouched() {
        let boxes = [box(a, center: 100), box(b, center: 300)]
        let centers = CardLayoutEngine.settled(boxes, within: 0...600, gap: gap)
        XCTAssertEqual(centers[UUID(uuidString: a)!]!, 100, accuracy: 0.001)
        XCTAssertEqual(centers[UUID(uuidString: b)!]!, 300, accuracy: 0.001)
    }

    func testSettledShiftsGroupLeftWhenRightEdgeOverflows() {
        let boxes = [box(a, center: 200), box(b, center: 260)]
        let centers = CardLayoutEngine.settled(boxes, within: 0...300, gap: gap)
        XCTAssertEqual(centers[UUID(uuidString: b)!]!, 300, accuracy: 0.001)
        XCTAssertEqual(centers[UUID(uuidString: a)!]!, 184, accuracy: 0.001)
    }

    func testSettledPacksFromLeftWhenContentIsWiderThanRange() {
        let boxes = [box(a, center: 50), box(b, center: 60), box(c, center: 70)]
        let centers = CardLayoutEngine.settled(boxes, within: 0...100, gap: gap)
        XCTAssertEqual(centers[UUID(uuidString: a)!]!, 50, accuracy: 0.001)
        XCTAssertEqual(centers[UUID(uuidString: b)!]!, 166, accuracy: 0.001)
        XCTAssertEqual(centers[UUID(uuidString: c)!]!, 282, accuracy: 0.001)
    }

    func testDraggingPushesRightNeighbourAway() {
        let boxes = [box(a, center: 100), box(b, center: 300), box(c, center: 500)]
        let layout = CardLayoutEngine.dragging(
            boxes, activeID: UUID(uuidString: a)!, activeCenter: 200, within: 0...800, gap: gap
        )
        XCTAssertEqual(layout.activeCenter, 200, accuracy: 0.001)
        XCTAssertEqual(layout.positions[UUID(uuidString: b)!]!, 316, accuracy: 0.001, "右侧卡片应被推开")
        XCTAssertEqual(layout.positions[UUID(uuidString: c)!]!, 500, accuracy: 0.001, "距离足够时不应移动")
    }

    func testDraggingPushesLeftNeighbourAway() {
        let boxes = [box(a, center: 100), box(b, center: 300), box(c, center: 500)]
        let layout = CardLayoutEngine.dragging(
            boxes, activeID: UUID(uuidString: a)!, activeCenter: 400, within: 0...800, gap: gap
        )
        XCTAssertEqual(layout.positions[UUID(uuidString: b)!]!, 284, accuracy: 0.001, "被越过的卡片应向左让出空位")
    }

    func testDraggingLeavesClearanceOnBothSides() {
        let boxes = [box(a, center: 100), box(b, center: 300), box(c, center: 500)]
        let activeID = UUID(uuidString: a)!
        let layout = CardLayoutEngine.dragging(
            boxes, activeID: activeID, activeCenter: 400, within: 0...800, gap: gap
        )
        let activeLeft = layout.activeCenter - 50
        let leftRight = layout.positions[UUID(uuidString: b)!]! + 50
        let activeRight = layout.activeCenter + 50
        let rightLeft = layout.positions[UUID(uuidString: c)!]! - 50
        XCTAssertEqual(activeLeft - leftRight, gap, accuracy: 0.001)
        XCTAssertEqual(rightLeft - activeRight, gap, accuracy: 0.001)
    }

    func testDraggingClampsActiveCenterToLeftBoundary() {
        let boxes = [box(a, center: 100), box(b, center: 300)]
        let layout = CardLayoutEngine.dragging(
            boxes, activeID: UUID(uuidString: a)!, activeCenter: -400, within: 116...800, gap: gap
        )
        XCTAssertEqual(layout.activeCenter, 116, accuracy: 0.001)
    }

    func testDraggingGivesUpWhenNeighbourCannotMovePastRightBoundary() {
        let boxes = [box(a, center: 100), box(b, center: 300)]
        let layout = CardLayoutEngine.dragging(
            boxes, activeID: UUID(uuidString: a)!, activeCenter: 400, within: 0...300, gap: gap
        )
        XCTAssertEqual(layout.activeCenter, 184, accuracy: 0.001)
        XCTAssertEqual(layout.positions[UUID(uuidString: b)!]!, 300, accuracy: 0.001)
    }
}
