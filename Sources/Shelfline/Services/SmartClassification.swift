import Foundation

enum SmartClassification {
    static func metadata(for item: ShelfItem) -> (group: String, tags: [String]) {
        switch item.kind {
        case .application:
            return ("应用", ["启动器"])
        case .todo:
            return ("计划", ["待办"])
        case .recentFiles:
            return ("文件", ["最近"])
        case .link:
            let host = item.host ?? "链接"
            return ("参考", [host])
        case .image:
            return ("素材", ["图片"])
        case .folder:
            return ("文件", ["文件夹"])
        case .file:
            let ext = item.url?.pathExtension.lowercased()
            return ("文档", [ext?.isEmpty == false ? ext! : "文件"])
        case .note:
            let content = "\(item.title) \(item.text ?? "")".lowercased()
            if content.contains("待办") || content.contains("todo") {
                return ("计划", ["待办"])
            }
            return ("灵感", ["便签"])
        }
    }
}
