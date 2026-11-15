import Foundation

enum ShelfItemKind: String, Codable {
    case file
    case folder
    case note
    case image
    case application
    case recentFiles
    case todo
}

enum ShelfItemOrigin: String, Codable {
    case manual
    case downloads
    case watched
    case screenshot
    case clipboard
}

struct TodoItem: Identifiable, Codable, Equatable {
    let id: UUID
    var text: String
    var isCompleted: Bool
    var dueDate: Date?

    init(id: UUID = UUID(), text: String, isCompleted: Bool = false, dueDate: Date? = nil) {
        self.id = id
        self.text = text
        self.isCompleted = isCompleted
        self.dueDate = dueDate
    }
}

struct ShelfItem: Identifiable, Codable, Equatable {
    let id: UUID
    var kind: ShelfItemKind
    var origin: ShelfItemOrigin
    var title: String
    var path: String?
    var text: String?
    var createdAt: Date
    var isPinned: Bool
    var isSessionOnly: Bool
    var normalizedX: Double? = nil
    var todos: [TodoItem]? = nil
    var group: String? = nil
    var tags: [String]? = nil
    var isArchived: Bool? = nil
    var reminderAt: Date? = nil
    var stackID: UUID? = nil
    var stackIndex: Int? = nil

    var archived: Bool { isArchived ?? false }
    var tagList: [String] { tags ?? [] }

    var url: URL? {
        path.map { URL(fileURLWithPath: $0) }
    }

    var todoText: String {
        (todos ?? [])
            .filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map { "\($0.isCompleted ? "☑" : "☐") \($0.text)" }
            .joined(separator: "\n")
    }

    static func file(url: URL, kind: ShelfItemKind, origin: ShelfItemOrigin, date: Date, sessionOnly: Bool = false) -> ShelfItem {
        ShelfItem(
            id: UUID(),
            kind: kind,
            origin: origin,
            title: url.lastPathComponent,
            path: url.path,
            text: nil,
            createdAt: date,
            isPinned: false,
            isSessionOnly: sessionOnly
        )
    }

    static func note(text: String) -> ShelfItem {
        let firstLine = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? "便签"
        return ShelfItem(
            id: UUID(),
            kind: .note,
            origin: .manual,
            title: String(firstLine.prefix(40)),
            path: nil,
            text: text,
            createdAt: Date(),
            isPinned: false,
            isSessionOnly: false
        )
    }

    static func recentFiles() -> ShelfItem {
        ShelfItem(
            id: UUID(),
            kind: .recentFiles,
            origin: .manual,
            title: "最近文件",
            path: nil,
            text: nil,
            createdAt: Date(),
            isPinned: false,
            isSessionOnly: false
        )
    }

    static func todo(todos: [TodoItem] = []) -> ShelfItem {
        ShelfItem(
            id: UUID(),
            kind: .todo,
            origin: .manual,
            title: "待办事项",
            path: nil,
            text: nil,
            createdAt: Date(),
            isPinned: false,
            isSessionOnly: false,
            todos: todos
        )
    }
}
