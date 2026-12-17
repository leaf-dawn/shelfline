import AppKit
import XCTest
@testable import Shelfline

final class RopeHandleTests: XCTestCase {
    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
    }

    func testCollapsedHeightFitsTheHandle() {
        XCTAssertGreaterThanOrEqual(RopeHandleView.collapsedHeight, RopeHandleView.height)
    }

    func testRopeSitsAtTopCenter() {
        let strip = CardStripView(store: ShelfStore(preview: true))
        strip.frame = NSRect(x: 0, y: 0, width: 900, height: 220)
        strip.layout()
        XCTAssertEqual(strip.ropeFrame, NSRect(x: (900 - RopeHandleView.width) / 2, y: 220 - RopeHandleView.height, width: RopeHandleView.width, height: RopeHandleView.height))

        strip.frame = NSRect(x: 0, y: 0, width: 60, height: RopeHandleView.collapsedHeight)
        strip.layout()
        XCTAssertEqual(strip.ropeFrame, NSRect(x: (60 - RopeHandleView.width) / 2, y: RopeHandleView.collapsedHeight - RopeHandleView.height, width: RopeHandleView.width, height: RopeHandleView.height))
    }

    func testCollapsingHidesRailControls() {
        let strip = CardStripView(store: ShelfStore(preview: true))
        strip.frame = NSRect(x: 0, y: 0, width: 900, height: 220)
        strip.layout()

        strip.setCollapsed(true)
        XCTAssertTrue(strip.isCollapsedState)
        XCTAssertFalse(strip.isShowingChips)

        strip.setCollapsed(false)
        XCTAssertFalse(strip.isCollapsedState)
        XCTAssertTrue(strip.isShowingChips)
    }

    func testPanelStatesShareTopEdgeAndHorizontalCenter() {
        let visible = NSRect(x: 0, y: 30, width: 2560, height: 1410)
        let collapsed = PanelGeometry.collapsedFrame(in: visible, width: 60, height: 52)
        let expanded = PanelGeometry.expandedFrame(height: 297, in: visible)

        XCTAssertEqual(collapsed.maxY, expanded.maxY)
        XCTAssertEqual(collapsed.midX, expanded.midX)
        XCTAssertEqual(collapsed.width, 60)
        XCTAssertEqual(collapsed.height, 52)
    }

    func testExpandedFrameSpansVisibleWidth() {
        let visible = NSRect(x: 100, y: 40, width: 1200, height: 800)
        let expanded = PanelGeometry.expandedFrame(height: 220, in: visible)

        XCTAssertEqual(expanded.minX, visible.minX)
        XCTAssertEqual(expanded.width, visible.width)
        XCTAssertEqual(expanded.maxY, visible.maxY)
    }

    func testPullClassifiesClicksAndExpansion() {
        XCTAssertTrue(PullMetrics.isClick(0))
        XCTAssertTrue(PullMetrics.isClick(2))
        XCTAssertFalse(PullMetrics.isClick(3))

        XCTAssertFalse(PullMetrics.shouldExpand(51))
        XCTAssertTrue(PullMetrics.shouldExpand(PullMetrics.expandThreshold))

        XCTAssertTrue(PullMetrics.isTap(dx: 1, dy: 2))
        XCTAssertFalse(PullMetrics.isTap(dx: 4, dy: 0))
        XCTAssertFalse(PullMetrics.isTap(dx: 0, dy: 3))
    }

    func testHorizontalOffsetIsClampedToScreen() {
        let maxOffset = 2560.0 / 2 - 60.0 / 2 - 8.0
        XCTAssertEqual(PullMetrics.clampOffsetX(0, visibleWidth: 2560, tabWidth: 60), 0)
        XCTAssertEqual(PullMetrics.clampOffsetX(2000, visibleWidth: 2560, tabWidth: 60), maxOffset, accuracy: 0.001)
        XCTAssertEqual(PullMetrics.clampOffsetX(-2000, visibleWidth: 2560, tabWidth: 60), -maxOffset, accuracy: 0.001)
        XCTAssertEqual(PullMetrics.clampOffsetX(500, visibleWidth: 2560, tabWidth: 60), 500, accuracy: 0.001)
    }

    func testRevealAlphaStaysHiddenThenFadesIn() {
        XCTAssertEqual(PullMetrics.revealAlpha(for: 0), 0)
        XCTAssertEqual(PullMetrics.revealAlpha(for: PullMetrics.revealStart), 0)
        XCTAssertLessThan(PullMetrics.revealAlpha(for: 60), 0.5)
        XCTAssertEqual(PullMetrics.revealAlpha(for: PullMetrics.revealFull), 1)
        XCTAssertEqual(PullMetrics.revealAlpha(for: 400), 1)

        var previous: CGFloat = -1
        for distance in stride(from: CGFloat(0), through: PullMetrics.revealFull, by: 10) {
            let alpha = PullMetrics.revealAlpha(for: distance)
            XCTAssertGreaterThanOrEqual(alpha, previous)
            XCTAssertLessThanOrEqual(alpha, 1)
            previous = alpha
        }
    }

    func testPanelHeightTracksPointerThenDamps() {
        let collapsed: CGFloat = 52
        let content: CGFloat = 252
        XCTAssertEqual(PullMetrics.panelHeight(collapsedHeight: collapsed, contentHeight: content, distance: 0), collapsed)
        XCTAssertEqual(PullMetrics.panelHeight(collapsedHeight: collapsed, contentHeight: content, distance: 80), collapsed + 80)

        let overshoot = PullMetrics.panelHeight(collapsedHeight: collapsed, contentHeight: content, distance: 400)
        XCTAssertEqual(overshoot, collapsed + 200 + 200 * 0.22, accuracy: 0.001)
        XCTAssertLessThan(overshoot, collapsed + 400)
    }

    func testHandleOffsetStopsAtContentHeight() {
        XCTAssertEqual(PullMetrics.handleOffset(contentHeight: 252, collapsedHeight: 52, distance: 30), 30)
        XCTAssertEqual(PullMetrics.handleOffset(contentHeight: 252, collapsedHeight: 52, distance: 400), 200)
    }

    func testDraggingRopeStretchesHandleToPanelHeight() {
        let strip = CardStripView(store: ShelfStore(preview: true))
        strip.frame = NSRect(x: 0, y: 0, width: 900, height: 220)
        strip.setRopePulling(true)
        strip.layout()
        XCTAssertEqual(strip.ropeFrame, NSRect(x: (900 - RopeHandleView.width) / 2, y: 0, width: RopeHandleView.width, height: 220))

        strip.setRopePulling(false)
        strip.layout()
        XCTAssertEqual(strip.ropeFrame.height, RopeHandleView.height)
    }

    func testContentAlphaCanBeDrivenIndependentlyOfRope() {
        let strip = CardStripView(store: ShelfStore(preview: true))
        strip.setContentAlphaImmediately(0)
        XCTAssertEqual(strip.contentAlpha, 0)
        strip.animateContentAlpha(1, duration: 0)
        XCTAssertEqual(strip.contentAlpha, 1)
    }
}
