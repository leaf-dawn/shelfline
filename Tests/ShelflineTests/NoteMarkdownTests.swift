import AppKit
import XCTest
@testable import Shelfline

final class NoteMarkdownTests: XCTestCase {
    func testShortTextKeepsMinimumNoteHeight() {
        XCTAssertEqual(CardMetrics.noteHeight(for: "一行字"), CardMetrics.noteMinHeight, accuracy: 0.001)
    }

    func testLongTextGrowsPastMinimumButStaysUnderLimit() {
        let text = (1...20).map { "第 \($0) 行内容" }.joined(separator: "\n")
        let height = CardMetrics.noteHeight(for: text)
        XCTAssertGreaterThan(height, CardMetrics.noteMinHeight)
        XCTAssertLessThanOrEqual(height, CardMetrics.noteMaxHeight)
    }

    func testVeryLongTextStopsAtMaximumHeight() {
        let text = (1...200).map { "第 \($0) 行内容" }.joined(separator: "\n")
        XCTAssertEqual(CardMetrics.noteHeight(for: text), CardMetrics.noteMaxHeight, accuracy: 0.001)
    }

    func testBoldMarkerProducesBoldFont() {
        let rendered = NoteMarkdown.render("**重点**", color: .labelColor)
        XCTAssertEqual(rendered.string, "重点")
        let font = rendered.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        XCTAssertNotNil(font)
        let traits = font.map { NSFontManager.shared.traits(of: $0) } ?? []
        XCTAssertTrue(traits.contains(.boldFontMask))
    }

    func testInlineCodeUsesMonospacedFont() {
        let rendered = NoteMarkdown.render("`code`", color: .labelColor)
        XCTAssertEqual(rendered.string, "code")
        let font = rendered.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        XCTAssertEqual(font?.isFixedPitch, true)
    }

    func testDoneCheckboxBecomesCheckedAndStruckThrough() {
        let rendered = NoteMarkdown.render("- [x] 完成", color: .labelColor)
        XCTAssertTrue(rendered.string.hasPrefix("☑"))
        var effective = NSRange()
        let style = rendered.attribute(.strikethroughStyle, at: rendered.length - 1, effectiveRange: &effective)
        XCTAssertEqual(style as? Int, NSUnderlineStyle.single.rawValue)
    }

    func testOpenCheckboxBecomesUnchecked() {
        let rendered = NoteMarkdown.render("- [ ] 待办", color: .labelColor)
        XCTAssertTrue(rendered.string.hasPrefix("☐"))
    }

    func testHeadingIsLargerThanBody() {
        let rendered = NoteMarkdown.render("## 标题", color: .labelColor)
        let font = rendered.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        XCTAssertNotNil(font)
        if let font {
            XCTAssertGreaterThan(font.pointSize, DesignTokens.Typography.cardBody.pointSize)
        }
    }

    func testPlainTextIsPreserved() {
        let rendered = NoteMarkdown.render("普通文字", color: .labelColor)
        XCTAssertEqual(rendered.string, "普通文字")
    }

    func testBulletBecomesDotMarker() {
        let rendered = NoteMarkdown.render("- 条目", color: .labelColor)
        XCTAssertTrue(rendered.string.hasPrefix("•"))
        XCTAssertTrue(rendered.string.contains("条目"))
    }

    func testMultipleLinesAreJoined() {
        let rendered = NoteMarkdown.render("# 标题\n- 一条\n普通", color: .labelColor)
        XCTAssertEqual(rendered.string.components(separatedBy: "\n").count, 3)
        XCTAssertTrue(rendered.string.hasSuffix("普通"))
    }

    func testModerateNoteTextFitsInsideItsCard() {
        let text = (1...8).map { "第 \($0) 行：一条足够长的便签内容，用来确认排版不会溢出。" }.joined(separator: "\n")
        let height = CardMetrics.noteHeight(for: text)
        let available = height - CardMetrics.noteTextTopInset - CardMetrics.noteTextBottomInset
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        let measured = (text as NSString).boundingRect(
            with: NSSize(width: CardMetrics.wideWidth - CardMetrics.noteTextInset * 2, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: DesignTokens.Typography.cardBody, .paragraphStyle: paragraph]
        ).height
        XCTAssertLessThanOrEqual(ceil(measured), available)
    }
}
