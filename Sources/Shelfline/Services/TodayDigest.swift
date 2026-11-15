import Foundation

struct TodayDigest {
    struct DueEntry: Equatable {
        let itemID: ShelfItem.ID
        let itemTitle: String
        let itemKind: ShelfItemKind
        let todoID: TodoItem.ID
        let todoText: String
        let dueDate: Date
    }

    struct ReminderEntry: Equatable {
        let itemID: ShelfItem.ID
        let itemTitle: String
        let itemKind: ShelfItemKind
        let reminderAt: Date
    }

    struct CompletionEntry: Equatable {
        let itemID: ShelfItem.ID
        let itemTitle: String
        let itemKind: ShelfItemKind
        let completedCount: Int
        let totalCount: Int
        let itemCreatedAt: Date
    }

    private(set) var dueToday: [DueEntry] = []
    private(set) var remindedToday: [ReminderEntry] = []
    private(set) var recentlyCompleted: [CompletionEntry] = []

    var isEmpty: Bool {
        dueToday.isEmpty && remindedToday.isEmpty && recentlyCompleted.isEmpty
    }

    init(items: [ShelfItem], now: Date = Date(), calendar: Calendar = .current) {
        let active = items.filter { !$0.archived }

        for item in active {
            for todo in item.todos ?? [] {
                guard !todo.isCompleted,
                      let dueDate = todo.dueDate,
                      calendar.isDate(dueDate, inSameDayAs: now),
                      !todo.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                dueToday.append(DueEntry(
                    itemID: item.id,
                    itemTitle: item.title,
                    itemKind: item.kind,
                    todoID: todo.id,
                    todoText: todo.text,
                    dueDate: dueDate
                ))
            }
        }
        dueToday.sort { $0.dueDate == $1.dueDate ? $0.todoText < $1.todoText : $0.dueDate < $1.dueDate }

        for item in active {
            guard let reminderAt = item.reminderAt, calendar.isDate(reminderAt, inSameDayAs: now) else { continue }
            remindedToday.append(ReminderEntry(
                itemID: item.id,
                itemTitle: item.title,
                itemKind: item.kind,
                reminderAt: reminderAt
            ))
        }
        remindedToday.sort { $0.reminderAt < $1.reminderAt }

        for item in active {
            let todos = (item.todos ?? []).filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            let completedCount = todos.filter(\.isCompleted).count
            guard completedCount > 0 else { continue }
            recentlyCompleted.append(CompletionEntry(
                itemID: item.id,
                itemTitle: item.title,
                itemKind: item.kind,
                completedCount: completedCount,
                totalCount: todos.count,
                itemCreatedAt: item.createdAt
            ))
        }
        recentlyCompleted.sort { $0.itemCreatedAt > $1.itemCreatedAt }
        recentlyCompleted = Array(recentlyCompleted.prefix(10))
    }
}
