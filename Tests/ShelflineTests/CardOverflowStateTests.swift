import XCTest
@testable import Shelfline

final class CardOverflowStateTests: XCTestCase {
    private let visible = CGRect(x: 0, y: 0, width: 1000, height: 220)

    func testNoOverflowWhenAllCardsFit() {
        let frames = [
            CGRect(x: 20, y: 0, width: 150, height: 166),
            CGRect(x: 200, y: 0, width: 220, height: 243),
            CGRect(x: 500, y: 0, width: 150, height: 166)
        ]
        let result = CardOverflowState.evaluate(frames: frames, visible: visible)
        XCTAssertEqual(result, .init(hiddenRight: 0, hasMoreRight: false, hasMoreLeft: false))
        XCTAssertFalse(result.isOverflowing)
    }

    func testFullyHiddenCardOnRightIsCounted() {
        let frames = [
            CGRect(x: 20, y: 0, width: 150, height: 166),
            CGRect(x: 900, y: 0, width: 150, height: 166),
            CGRect(x: 1100, y: 0, width: 220, height: 243)
        ]
        let result = CardOverflowState.evaluate(frames: frames, visible: visible)
        XCTAssertEqual(result.hiddenRight, 1)
        XCTAssertTrue(result.hasMoreRight)
        XCTAssertFalse(result.hasMoreLeft)
    }

    func testPartiallyVisibleCardShowsMoreRightWithoutCount() {
        let frames = [
            CGRect(x: 20, y: 0, width: 150, height: 166),
            CGRect(x: 960, y: 0, width: 150, height: 166)
        ]
        let result = CardOverflowState.evaluate(frames: frames, visible: visible)
        XCTAssertEqual(result.hiddenRight, 0)
        XCTAssertTrue(result.hasMoreRight)
        XCTAssertFalse(result.hasMoreLeft)
    }

    func testScrolledRightEdgeReportsMoreLeft() {
        let scrolled = CGRect(x: 800, y: 0, width: 1000, height: 220)
        let frames = [
            CGRect(x: 20, y: 0, width: 150, height: 166),
            CGRect(x: 900, y: 0, width: 150, height: 166),
            CGRect(x: 1100, y: 0, width: 220, height: 243)
        ]
        let result = CardOverflowState.evaluate(frames: frames, visible: scrolled)
        XCTAssertEqual(result.hiddenRight, 0)
        XCTAssertFalse(result.hasMoreRight)
        XCTAssertTrue(result.hasMoreLeft)
    }

    func testEmptyFramesAreNotOverflowing() {
        let result = CardOverflowState.evaluate(frames: [], visible: visible)
        XCTAssertEqual(result, .init(hiddenRight: 0, hasMoreRight: false, hasMoreLeft: false))
    }
}
