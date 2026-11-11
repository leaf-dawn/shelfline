import XCTest
@testable import Shelfline

final class DocumentExporterTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testTXTExportIncludesTitleBodyAndTodo() throws {
        let url = directory.appendingPathComponent("export.txt")
        let items = [ShelfItem.note(text: "标题\n正文"), ShelfItem.todo(todos: [TodoItem(text: "任务")])]
        try DocumentExporter.export(items: items, format: .txt, to: url)

        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(text.contains("标题"))
        XCTAssertTrue(text.contains("正文"))
        XCTAssertTrue(text.contains("☐ 任务"))
    }

    func testDOCXExportIsValidZipWithDocumentXML() throws {
        let url = directory.appendingPathComponent("export.docx")
        try DocumentExporter.export(items: [ShelfItem.note(text: "A&B <标题>")], format: .docx, to: url)
        let data = try Data(contentsOf: url)
        XCTAssertGreaterThan(data.count, 500)
        XCTAssertEqual(data.prefix(2), Data("PK".utf8))

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-p", url.path, "word/document.xml"]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
        let xml = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        XCTAssertTrue(xml.contains("A&amp;B &lt;标题&gt;"))
    }
}
