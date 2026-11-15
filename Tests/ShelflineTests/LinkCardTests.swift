import AppKit
import XCTest
@testable import Shelfline

final class LinkCardTests: XCTestCase {
    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
    }

    func testAddLinkStoresURLAndHostTitle() throws {
        let store = ShelfStore(preview: true)
        let url = try XCTUnwrap(URL(string: "https://www.example.com/docs/page?q=1"))
        let item = store.addLink(url: url)

        XCTAssertEqual(item.kind, .link)
        XCTAssertEqual(item.path, "https://www.example.com/docs/page?q=1")
        XCTAssertEqual(item.title, "example.com")
        XCTAssertEqual(item.host, "example.com")
        XCTAssertEqual(item.url?.absoluteString, "https://www.example.com/docs/page?q=1")
    }

    func testAddLinkKeepsExplicitTitle() throws {
        let store = ShelfStore(preview: true)
        let url = try XCTUnwrap(URL(string: "https://example.com/a"))
        let item = store.addLink(url: url, title: "  参考文档  ")

        XCTAssertEqual(item.title, "参考文档")
    }

    func testAddLinkDeduplicatesSameURL() throws {
        let store = ShelfStore(preview: true)
        let url = try XCTUnwrap(URL(string: "https://example.com/same"))
        let first = store.addLink(url: url)
        let second = store.addLink(url: url)

        XCTAssertEqual(first.id, second.id)
        XCTAssertEqual(store.items.filter { $0.kind == .link }.count, 1)
    }

    func testLinksAreNotRecordedAsRecentFiles() throws {
        let store = ShelfStore(preview: true)
        let url = try XCTUnwrap(URL(string: "https://example.com/recent"))
        store.addLink(url: url)

        XCTAssertTrue(store.sortedRecentFiles.isEmpty)
    }

    func testLinkSizeMatchesWideCard() {
        XCTAssertEqual(CardMetrics.size(for: .link).width, CardMetrics.linkSize.width, accuracy: 0.001)
        XCTAssertEqual(CardMetrics.linkSize.width, CardMetrics.wideWidth, accuracy: 0.001)
        XCTAssertEqual(CardMetrics.linkSize.height, CardMetrics.height, accuracy: 0.001)
    }

    func testWebURLDetection() {
        XCTAssertEqual(QuickCaptureController.webURL(from: "https://example.com/a?b=1")?.absoluteString, "https://example.com/a?b=1")
        XCTAssertEqual(QuickCaptureController.webURL(from: " www.example.com/post ")?.absoluteString, "https://www.example.com/post")
        XCTAssertNil(QuickCaptureController.webURL(from: "example.com"))
        XCTAssertNil(QuickCaptureController.webURL(from: "灵感笔记"))
        XCTAssertNil(QuickCaptureController.webURL(from: "/tmp/file.txt"))
        XCTAssertNil(QuickCaptureController.webURL(from: "file:///tmp/file.txt"))
    }

    func testNoteCaptureTurnsURLIntoLinkCard() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ShelfStore(preview: true, stateURL: directory.appendingPathComponent("state.json"))
        let controller = QuickCaptureController(store: store)

        let item = try XCTUnwrap(controller.capture(text: "https://example.com/article", kind: .note))
        XCTAssertEqual(item.kind, .link)
        XCTAssertEqual(item.path, "https://example.com/article")
        XCTAssertTrue(store.items.filter { $0.kind == .note }.isEmpty)
    }

    func testLinkCaptureRejectsPlainText() {
        let store = ShelfStore(preview: true)
        let controller = QuickCaptureController(store: store)

        XCTAssertNil(controller.capture(text: "随便写点什么", kind: .link))
        XCTAssertTrue(store.items.isEmpty)
    }

    func testLinkCardShowsURLText() throws {
        let store = ShelfStore(preview: true)
        let item = store.addLink(url: try XCTUnwrap(URL(string: "https://example.com/reading")))
        let container = CardContainerView(store: store)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 900, height: 300))
        scroll.documentView = container
        container.reloadCards()

        let card = try XCTUnwrap(container.subviews.compactMap { $0 as? ShelfCardView }.first { $0.shelfItemID == item.id })
        XCTAssertEqual(card.linkText, "https://example.com/reading")
        XCTAssertEqual(card.frame.width, CardMetrics.linkSize.width, accuracy: 0.001)
    }
}
