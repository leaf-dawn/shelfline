import XCTest
@testable import Shelfline

final class CommandPaletteTests: XCTestCase {
    private let commands = [
        CommandPaletteCommand(title: "新建便签", subtitle: "挂一张空白便签", symbolName: "note.text") {},
        CommandPaletteCommand(title: "导出 TXT", subtitle: "纯文本导出", symbolName: "doc") {},
        CommandPaletteCommand(title: "外观：深色", subtitle: "切换整体配色主题", symbolName: "paintpalette") {}
    ]

    func testEmptyQueryKeepsEveryCommand() {
        XCTAssertEqual(CommandPaletteFilter.filter(commands, query: "").map(\.title), commands.map(\.title))
        XCTAssertEqual(CommandPaletteFilter.filter(commands, query: "   ").count, commands.count)
    }

    func testMatchesTitleSubstring() {
        let titles = CommandPaletteFilter.filter(commands, query: "便签").map(\.title)
        XCTAssertEqual(titles, ["新建便签"])
    }

    func testMatchesSubtitleAndThemeName() {
        XCTAssertEqual(CommandPaletteFilter.filter(commands, query: "纯文本").map(\.title), ["导出 TXT"])
        XCTAssertEqual(CommandPaletteFilter.filter(commands, query: "深色").map(\.title), ["外观：深色"])
    }

    func testMultiTokenQueryRequiresEveryToken() {
        XCTAssertEqual(CommandPaletteFilter.filter(commands, query: "导出 txt").map(\.title), ["导出 TXT"])
        XCTAssertTrue(CommandPaletteFilter.filter(commands, query: "便签 导出").isEmpty)
    }

    func testQueryIsCaseInsensitive() {
        XCTAssertEqual(CommandPaletteFilter.filter(commands, query: "txt").count, 1)
        XCTAssertEqual(CommandPaletteFilter.filter(commands, query: "TXT").count, 1)
    }

    func testUnmatchedQueryReturnsNothing() {
        XCTAssertTrue(CommandPaletteFilter.filter(commands, query: "zzzz").isEmpty)
    }
}
