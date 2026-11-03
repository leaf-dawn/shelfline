import XCTest
@testable import Shelfline

final class PanelVisibilityPolicyTests: XCTestCase {
    func testVisiblePanelHidesOnlyAfterPointerLeavesForDelay() {
        XCTAssertFalse(shouldHide(elapsed: 0.84))
        XCTAssertTrue(shouldHide(elapsed: 0.86))
    }

    func testPinnedDraggingOrHoveredPanelDoesNotHide() {
        XCTAssertFalse(shouldHide(keepsVisible: true, elapsed: 10))
        XCTAssertFalse(shouldHide(isDragging: true, elapsed: 10))
        XCTAssertFalse(shouldHide(isPointerInside: true, elapsed: 10))
    }

    func testRevealRequiresTopEdgeAndEnabledAutomaticReveal() {
        XCTAssertTrue(PanelVisibilityPolicy.shouldReveal(isVisible: false, isPaused: false, isPointerAtTopEdge: true))
        XCTAssertFalse(PanelVisibilityPolicy.shouldReveal(isVisible: true, isPaused: false, isPointerAtTopEdge: true))
        XCTAssertFalse(PanelVisibilityPolicy.shouldReveal(isVisible: false, isPaused: true, isPointerAtTopEdge: true))
        XCTAssertFalse(PanelVisibilityPolicy.shouldReveal(isVisible: false, isPaused: false, isPointerAtTopEdge: false))
    }

    private func shouldHide(
        keepsVisible: Bool = false,
        isDragging: Bool = false,
        isPointerInside: Bool = false,
        elapsed: TimeInterval
    ) -> Bool {
        PanelVisibilityPolicy.shouldHide(
            isVisible: true,
            keepsVisible: keepsVisible,
            isDragging: isDragging,
            isPointerInside: isPointerInside,
            elapsed: elapsed
        )
    }
}
