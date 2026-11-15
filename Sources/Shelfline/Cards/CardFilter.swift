import Foundation

struct CardFilter: Equatable {
    var text: String = ""
    var kinds: Set<ShelfItemKind> = []

    var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isActive: Bool {
        !trimmedText.isEmpty || !kinds.isEmpty
    }

    func matches(_ item: ShelfItem) -> Bool {
        if !kinds.isEmpty, !kinds.contains(item.kind) { return false }
        let query = trimmedText.lowercased()
        guard !query.isEmpty else { return true }

        var haystack: [String] = [item.title, item.group ?? ""]
        haystack.append(contentsOf: item.tagList)
        if let text = item.text { haystack.append(text) }
        if let path = item.path {
            haystack.append((path as NSString).lastPathComponent)
            haystack.append(path)
        }
        if let todos = item.todos {
            haystack.append(contentsOf: todos.map(\.text))
        }
        return haystack.contains { $0.lowercased().contains(query) }
    }
}
