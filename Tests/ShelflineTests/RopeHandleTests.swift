import AppKit
import XCTest
@testable import Shelfline

final class RopeHandleTests: XCTestCase {
    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
    }

    func testPullingDownGrowsPanelHeight() {
        XCTAssertEqual(
            RopeHandleView.pulledHeight(base: 52, translation: 40, minimum: 52, maximum: 220),
            92
        )
    }

    func testPulledHeightStaysInsideBounds() {
        XCTAssertEqual(
            RopeHandleView.pulledHeight(base: 52, translation: 400, minimum: 52, maximum: 220),
            220
        )
        XCTAssertEqual(
            RopeHandleView.pulledHeight(base: 140, translation: -200, minimum: 52, maximum: 220),
            52
        )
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

    func testPushingUpCollapsesDespiteSmallScreenMargin() {
        XCTAssertTrue(RopeHandleView.shouldCollapse(height: 280, translation: -20, minimum: 52))
        XCTAssertFalse(RopeHandleView.shouldCollapse(height: 280, translation: 6, minimum: 52))
    }

    func testShortPullCollapses() {
        XCTAssertTrue(RopeHandleView.shouldCollapse(height: 86, translation: 34, minimum: 52))
        XCTAssertFalse(RopeHandleView.shouldCollapse(height: 220, translation: 168, minimum: 52))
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

    func testContentAlphaCanBeDrivenIndependentlyOfRope() {
        let strip = CardStripView(store: ShelfStore(preview: true))
        strip.setContentAlphaImmediately(0)
        XCTAssertEqual(strip.contentAlpha, 0)
        strip.animateContentAlpha(1, duration: 0)
        XCTAssertEqual(strip.contentAlpha, 1)
    }
}
