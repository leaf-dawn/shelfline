import XCTest
@testable import Shelfline

final class CardMetricsTests: XCTestCase {
    func testCardHangsBelowRopeAndClipStraddlesIt() {
        let cardTop = CardMetrics.y + CardMetrics.height
        XCTAssertLessThan(cardTop, CardMetrics.ropeY)
        XCTAssertLessThanOrEqual(CardMetrics.paperclipFrame.minY, CardMetrics.ropeY)
        XCTAssertGreaterThanOrEqual(CardMetrics.paperclipFrame.maxY, CardMetrics.ropeY)
        XCTAssertGreaterThan(CardMetrics.ropeY - cardTop, 8)
    }

    func testTopAnchoredMetricsMatchLegacyGeometry() {
        XCTAssertEqual(CardMetrics.ropeY(for: CardMetrics.panelHeight), CardMetrics.ropeY, accuracy: 0.001)
        XCTAssertEqual(CardMetrics.cardY(for: CardMetrics.panelHeight), CardMetrics.y, accuracy: 0.001)
        XCTAssertEqual(CardMetrics.panelHeight(forCardHeight: CardMetrics.height), CardMetrics.panelHeight, accuracy: 0.001)
    }

    func testNoteCardScalesProportionally() {
        let ratio = CardMetrics.noteSize.width / CardMetrics.noteSize.height
        let baseRatio = CardMetrics.width / CardMetrics.height
        XCTAssertEqual(ratio, baseRatio, accuracy: 0.01)
        XCTAssertGreaterThan(CardMetrics.noteSize.width, CardMetrics.width)
        XCTAssertGreaterThan(CardMetrics.noteSize.height, CardMetrics.height)
    }

    func testNoteCardFitsItsPanelHeight() {
        let panelHeight = CardMetrics.panelHeight(forCardHeight: CardMetrics.noteSize.height)
        let cardY = CardMetrics.cardY(for: panelHeight, cardHeight: CardMetrics.noteSize.height)
        let ropeY = CardMetrics.ropeY(for: panelHeight)

        XCTAssertEqual(cardY, CardMetrics.cardBottomPadding, accuracy: 0.001)
        XCTAssertEqual(cardY + CardMetrics.noteSize.height, ropeY - 12, accuracy: 0.001)
    }

    func testNotePaperclipStillStraddlesRope() {
        let panelHeight = CardMetrics.panelHeight(forCardHeight: CardMetrics.noteSize.height)
        let cardY = CardMetrics.cardY(for: panelHeight, cardHeight: CardMetrics.noteSize.height)
        let clip = CardMetrics.paperclipFrame(for: CardMetrics.noteSize)
        let ropeY = CardMetrics.ropeY(for: panelHeight)

        XCTAssertLessThanOrEqual(cardY + clip.minY, ropeY)
        XCTAssertGreaterThanOrEqual(cardY + clip.maxY, ropeY)
    }
}
