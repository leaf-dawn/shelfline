import AppKit
import XCTest
@testable import Shelfline

final class NoteClickEditingTests: XCTestCase {
    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
    }

    func testSingleClickOnExcerptTextStartsInlineEditing() {
        let (window, card) = makeWindowWithNote()
        click(on: card, at: NSPoint(x: card.bounds.midX, y: card.bounds.height * 0.66), in: window)

        let textView = card.subviews.compactMap { ($0 as? NSScrollView)?.documentView as? NSTextView }.first
        XCTAssertNotNil(textView, "单击正文区域应进入编辑状态")
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
        XCTAssertTrue(window.firstResponder === textView, "编辑器应持有键盘焦点")
    }

    func testSingleClickOnCardMarginStartsInlineEditing() {
        let (window, card) = makeWindowWithNote()
        click(on: card, at: NSPoint(x: card.bounds.midX, y: 20), in: window)

        let textView = card.subviews.compactMap { ($0 as? NSScrollView)?.documentView as? NSTextView }.first
        XCTAssertNotNil(textView, "单击卡片空白区域应进入编辑状态")
    }

    private func makeWindowWithNote() -> (NSWindow, ShelfCardView) {
        let store = ShelfStore(preview: true)
        let note = store.addNote(text: "点击正文区域")
        let container = CardContainerView(store: store)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 1500, height: 300))
        scroll.documentView = container
        container.reloadCards()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1500, height: 300), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = scroll
        window.makeKeyAndOrderFront(nil)
        container.revealItem(id: note.id)
        guard let card = container.subviews.compactMap({ $0 as? ShelfCardView }).first(where: { $0.shelfItemID == note.id }) else {
            fatalError("missing card")
        }
        return (window, card)
    }

    private func click(on card: ShelfCardView, at pointInCard: NSPoint, in window: NSWindow) {
        let pointInWindow = card.convert(pointInCard, to: nil)
        let screenPoint = window.convertToScreen(NSRect(origin: pointInWindow, size: .zero)).origin
        guard let down = NSEvent.mouseEvent(with: .leftMouseDown, location: screenPoint, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1),
              let up = NSEvent.mouseEvent(with: .leftMouseUp, location: screenPoint, modifierFlags: [], timestamp: 0.05, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1) else {
            XCTFail("无法合成点击事件")
            return
        }
        window.sendEvent(down)
        window.sendEvent(up)
    }
}
