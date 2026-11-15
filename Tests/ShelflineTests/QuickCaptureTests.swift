import XCTest
@testable import Shelfline

final class QuickCaptureTests: XCTestCase {
    private var directory: URL!
    private var stateURL: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        stateURL = directory.appendingPathComponent("state.json")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeController() -> QuickCaptureController {
        QuickCaptureController(store: ShelfStore(preview: true, stateURL: stateURL))
    }

    func testNoteCaptureTrimsWhitespace() {
        let controller = makeController()
        let item = controller.capture(text: "  灵感  ", kind: .note)
        XCTAssertEqual(item?.kind, .note)
        XCTAssertEqual(item?.text, "灵感")
    }

    func testEmptyTextIsIgnored() {
        let controller = makeController()
        XCTAssertNil(controller.capture(text: "   \n ", kind: .note))
    }

    func testTodoCaptureReusesMostRecentCard() {
        let controller = makeController()
        let first = controller.capture(text: "第一件事", kind: .todo)
        let second = controller.capture(text: "第二件事", kind: .todo)
        XCTAssertEqual(first?.id, second?.id)
        XCTAssertEqual(second?.todos?.map(\.text), ["第一件事", "第二件事"])
        XCTAssertEqual(controller.capture(text: "", kind: .todo), nil)
    }

    func testFileCaptureRecognizesExistingPath() throws {
        let controller = makeController()
        let file = directory.appendingPathComponent("sample.txt")
        try "hello".write(to: file, atomically: true, encoding: .utf8)

        let item = controller.capture(text: file.path, kind: .file)
        XCTAssertEqual(item?.kind, .file)
        XCTAssertEqual(item?.path, file.path)

        XCTAssertNil(controller.capture(text: directory.appendingPathComponent("missing.txt").path, kind: .file))
    }

    func testResolvedLocalURLExpandsTildeAndFileScheme() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        XCTAssertEqual(QuickCaptureController.resolvedLocalURL(from: "~")?.path, home.path)
        XCTAssertEqual(QuickCaptureController.resolvedLocalURL(from: "file://" + home.path)?.path, home.path)
        XCTAssertNil(QuickCaptureController.resolvedLocalURL(from: "https://example.com"))
        XCTAssertNil(QuickCaptureController.resolvedLocalURL(from: "/path/that/does/not/exist"))
    }

    func testKindDetectionForFolderAndApplication() throws {
        let folder = directory.appendingPathComponent("Folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        XCTAssertEqual(QuickCaptureController.kind(for: folder), .folder)

        let app = directory.appendingPathComponent("Shelfline.app", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        XCTAssertEqual(QuickCaptureController.kind(for: app), .application)
    }
}
