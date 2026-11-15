import AppKit
import XCTest
@testable import Shelfline

final class RecentFilesCardTests: XCTestCase {
    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
    }

    func testRecentFilesCardListsNewestFilesFirst() {
        let (store, container) = makeContainer()
        store.addFile(
            url: URL(fileURLWithPath: "/tmp/shelfline-older.txt"),
            kind: .file,
            origin: .manual,
            date: Date(timeIntervalSinceNow: -60)
        )
        store.addFile(
            url: URL(fileURLWithPath: "/tmp/shelfline-newer.txt"),
            kind: .file,
            origin: .manual,
            date: Date(timeIntervalSinceNow: -5)
        )
        let card = store.addRecentFilesCard()
        container.reloadCards()

        let view = cardView(for: card.id, in: container)
        XCTAssertEqual(view.recentRowTitles, ["shelfline-newer.txt", "shelfline-older.txt"])
        XCTAssertFalse(view.isRecentEmptyStateVisible)
    }

    func testRecentFilesCardLimitsRowsToFour() {
        let (store, container) = makeContainer()
        for index in 0..<6 {
            store.addFile(
                url: URL(fileURLWithPath: "/tmp/shelfline-\(index).txt"),
                kind: .file,
                origin: .manual,
                date: Date(timeIntervalSinceNow: TimeInterval(-index))
            )
        }
        let card = store.addRecentFilesCard()
        container.reloadCards()

        let view = cardView(for: card.id, in: container)
        XCTAssertEqual(view.recentRowTitles.count, 4)
        XCTAssertEqual(view.recentRowTitles.first, "shelfline-0.txt")
    }

    func testRecentFilesCardShowsEmptyState() {
        let (store, container) = makeContainer()
        let card = store.addRecentFilesCard()
        container.reloadCards()

        let view = cardView(for: card.id, in: container)
        XCTAssertTrue(view.recentRowTitles.isEmpty)
        XCTAssertTrue(view.isRecentEmptyStateVisible)
    }

    func testRecentFilesCardRefreshesWhenFilesChange() {
        let (store, container) = makeContainer()
        let card = store.addRecentFilesCard()
        container.reloadCards()
        let view = cardView(for: card.id, in: container)
        XCTAssertTrue(view.recentRowTitles.isEmpty)

        store.addFile(
            url: URL(fileURLWithPath: "/tmp/shelfline-live.txt"),
            kind: .file,
            origin: .manual
        )
        container.reloadCards()

        XCTAssertEqual(view.recentRowTitles, ["shelfline-live.txt"])
    }

    func testApplicationCardShowsLaunchStatus() {
        let (store, container) = makeContainer()
        store.addFile(
            url: URL(fileURLWithPath: "/Applications/Example.app"),
            kind: .application,
            origin: .manual
        )
        let note = store.addNote(text: "便签")
        container.reloadCards()

        let appCard = cardView(for: store.visibleItems.first(where: { $0.kind == .application })!.id, in: container)
        XCTAssertEqual(appCard.applicationStatusText, "单击打开")
        XCTAssertEqual(cardView(for: note.id, in: container).applicationStatusText, "")
    }

    func testRecentFilesCardIsWide() {
        let (store, container) = makeContainer()
        let card = store.addRecentFilesCard()
        container.reloadCards()

        let view = cardView(for: card.id, in: container)
        XCTAssertEqual(view.frame.width, CardMetrics.recentSize.width, accuracy: 0.001)
        XCTAssertEqual(view.frame.height, CardMetrics.recentSize.height, accuracy: 0.001)
    }

    private func makeContainer() -> (ShelfStore, CardContainerView) {
        let store = ShelfStore(preview: true)
        let container = CardContainerView(store: store)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 900, height: 300))
        scroll.documentView = container
        container.reloadCards()
        return (store, container)
    }

    private func cardView(for id: ShelfItem.ID, in container: CardContainerView) -> ShelfCardView {
        guard let card = container.subviews.compactMap({ $0 as? ShelfCardView }).first(where: { $0.shelfItemID == id }) else {
            XCTFail("找不到卡片 \(id)")
            fatalError("missing card")
        }
        return card
    }
}
