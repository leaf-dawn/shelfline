import AppKit
import XCTest
@testable import Shelfline

final class NoteEditorControllerTests: XCTestCase {
    func testClosingEditorFlushesUnsavedDraft() {
        var drafts: [String] = []
        let controller = NoteEditorController(
            text: "未保存内容",
            onSave: { _ in },
            onDraftChange: { drafts.append($0) }
        )

        controller.panel.close()
        XCTAssertEqual(drafts.last, "未保存内容")
    }
}
