import XCTest
@testable import Shelfline

final class TodayTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)
    private let now = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 11, day: 15, hour: 10))!

    func testDueTodayOnlyIncludesUnfinishedTodosDueSameDay() {
        let item = makeItem(todos: [
            TodoItem(text: "今天要做", dueDate: now),
            TodoItem(text: "今天已做完", isCompleted: true, dueDate: now),
            TodoItem(text: "明天再做", dueDate: calendar.date(byAdding: .day, value: 1, to: now)),
            TodoItem(text: "没有日期")
        ])

        let digest = TodayDigest(items: [item], now: now, calendar: calendar)

        XCTAssertEqual(digest.dueToday.map(\.todoText), ["今天要做"])
        XCTAssertEqual(digest.dueToday.first?.itemID, item.id)
    }

    func testDueTodayIgnoresEmptyTodoText() {
        let item = makeItem(todos: [TodoItem(text: "   ", dueDate: now)])
        let digest = TodayDigest(items: [item], now: now, calendar: calendar)
        XCTAssertTrue(digest.dueToday.isEmpty)
    }

    func testArchivedItemsAreExcludedEverywhere() {
        var item = makeItem(todos: [
            TodoItem(text: "今天要做", dueDate: now),
            TodoItem(text: "已完成", isCompleted: true)
        ])
        item.isArchived = true
        item.reminderAt = now

        let digest = TodayDigest(items: [item], now: now, calendar: calendar)

        XCTAssertTrue(digest.dueToday.isEmpty)
        XCTAssertTrue(digest.remindedToday.isEmpty)
        XCTAssertTrue(digest.recentlyCompleted.isEmpty)
    }

    func testRemindersOnlyIncludeToday() {
        let today = makeItem(reminderAt: now)
        let yesterday = makeItem(reminderAt: calendar.date(byAdding: .day, value: -1, to: now))

        let digest = TodayDigest(items: [today, yesterday], now: now, calendar: calendar)

        XCTAssertEqual(digest.remindedToday.map(\.itemID), [today.id])
    }

    func testCompletedTodosFeedRecentCompletions() {
        let older = makeItem(createdAt: calendar.date(byAdding: .hour, value: -3, to: now)!, todos: [
            TodoItem(text: "完成一", isCompleted: true),
            TodoItem(text: "完成二", isCompleted: true),
            TodoItem(text: "未完成")
        ])
        let newer = makeItem(createdAt: now, todos: [
            TodoItem(text: "刚完成", isCompleted: true)
        ])

        let digest = TodayDigest(items: [older, newer], now: now, calendar: calendar)

        XCTAssertEqual(digest.recentlyCompleted.map(\.itemID), [newer.id, older.id])
        XCTAssertEqual(digest.recentlyCompleted.last?.completedCount, 2)
        XCTAssertEqual(digest.recentlyCompleted.last?.totalCount, 3)
        XCTAssertTrue(digest.dueToday.isEmpty)
    }

    func testRecentCompletionsAreCappedAtTen() {
        let items = (0..<14).map { offset in
            makeItem(
                createdAt: calendar.date(byAdding: .minute, value: -offset, to: now)!,
                todos: [TodoItem(text: "完成 \(offset)", isCompleted: true)]
            )
        }

        let digest = TodayDigest(items: items, now: now, calendar: calendar)

        XCTAssertEqual(digest.recentlyCompleted.count, 10)
        XCTAssertEqual(digest.recentlyCompleted.first?.itemID, items[0].id)
    }

    func testEmptyDigest() {
        let digest = TodayDigest(items: [makeItem(todos: [TodoItem(text: "以后再说")])], now: now, calendar: calendar)
        XCTAssertTrue(digest.isEmpty)
    }

    private func makeItem(
        kind: ShelfItemKind = .todo,
        createdAt: Date = Date(),
        todos: [TodoItem]? = nil,
        reminderAt: Date? = nil
    ) -> ShelfItem {
        ShelfItem(
            id: UUID(),
            kind: kind,
            origin: .manual,
            title: "测试卡片",
            path: nil,
            text: nil,
            createdAt: createdAt,
            isPinned: false,
            isSessionOnly: false,
            todos: todos,
            reminderAt: reminderAt
        )
    }
}
