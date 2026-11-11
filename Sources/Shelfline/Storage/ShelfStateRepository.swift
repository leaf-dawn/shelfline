import Foundation

struct ShelfSavedState: Codable {
    static let currentSchemaVersion = 5

    var schemaVersion: Int? = ShelfSavedState.currentSchemaVersion
    var revision: Int? = 0
    var items: [ShelfItem]
    var hiddenPaths: Set<String>
    var recentFiles: [ShelfItem]?
    var orderedIDs: [UUID]?
    var deletedItems: [ShelfItem]?
    var noteDraft: String?
    var customGroups: [String]?
    var customTags: [String]?
}

enum ShelfStateRepositoryError: LocalizedError {
    case unsupportedSchema(Int)
    case writeBlocked(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedSchema(let version):
            return "状态文件版本 \(version) 高于当前支持版本，已禁止覆盖。"
        case .writeBlocked(let reason):
            return reason
        }
    }
}

final class ShelfStateRepository {
    private let stateURL: URL
    private let backupURL: URL
    private var shouldBackupPrimary = false
    private(set) var canWrite = true
    private(set) var lastError: String?

    init(stateURL: URL) {
        self.stateURL = stateURL
        backupURL = stateURL.deletingLastPathComponent().appendingPathComponent("state.bak.json")
    }

    func load() -> ShelfSavedState? {
        lastError = nil
        canWrite = true
        shouldBackupPrimary = false
        let fileManager = FileManager.default
        let hasPrimary = fileManager.fileExists(atPath: stateURL.path)
        let hasBackup = fileManager.fileExists(atPath: backupURL.path)
        guard hasPrimary || hasBackup else { return nil }

        if hasPrimary {
            do {
                let state = try readState(at: stateURL)
                shouldBackupPrimary = true
                return state
            } catch ShelfStateRepositoryError.unsupportedSchema {
                canWrite = false
                lastError = "检测到较新版本的状态文件，已禁止写入以避免数据丢失。"
                return nil
            } catch {
                guard preserveDamagedPrimary() else { return nil }
            }
        }

        if hasBackup {
            do {
                let state = try readState(at: backupURL)
                lastError = "主状态无法读取，已从备份恢复；损坏文件已单独保留。"
                return state
            } catch {
                canWrite = false
                lastError = "主状态和备份都无法读取，已禁止覆盖，请从导出备份恢复。"
            }
        } else {
            canWrite = false
            lastError = "主状态无法读取且没有备份，已禁止覆盖。"
        }
        return nil
    }

    func save(_ state: ShelfSavedState) throws {
        guard canWrite else {
            throw ShelfStateRepositoryError.writeBlocked(lastError ?? "当前状态文件已禁止写入。")
        }
        if shouldBackupPrimary {
            let previous = try Data(contentsOf: stateURL)
            _ = try decodeState(from: previous)
            try previous.write(to: backupURL, options: .atomic)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(state)
        try data.write(to: stateURL, options: .atomic)
        shouldBackupPrimary = true
    }

    func export(_ state: ShelfSavedState, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(state)
        try data.write(to: url, options: .atomic)
    }

    func readBackup(from url: URL) throws -> ShelfSavedState {
        try readState(at: url)
    }

    private func readState(at url: URL) throws -> ShelfSavedState {
        let data = try Data(contentsOf: url)
        return try decodeState(from: data)
    }

    private func decodeState(from data: Data) throws -> ShelfSavedState {
        let state = try JSONDecoder().decode(ShelfSavedState.self, from: data)
        let version = state.schemaVersion ?? 0
        guard version <= ShelfSavedState.currentSchemaVersion else {
            throw ShelfStateRepositoryError.unsupportedSchema(version)
        }
        return state
    }

    private func preserveDamagedPrimary() -> Bool {
        do {
            let data = try Data(contentsOf: stateURL)
            let name = "state.corrupt-\(UUID().uuidString).json"
            let damagedURL = stateURL.deletingLastPathComponent().appendingPathComponent(name)
            try data.write(to: damagedURL, options: .atomic)
            return true
        } catch {
            canWrite = false
            lastError = "无法保留损坏的状态文件，已禁止覆盖。"
            return false
        }
    }
}
