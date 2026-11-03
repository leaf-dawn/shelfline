import Darwin
import Foundation

final class FolderWatcher {
    private let directory: URL
    private let includes: (URL) -> Bool
    private let onFile: (URL, Date) -> Void
    private var source: DispatchSourceFileSystemObject?
    private var timer: Timer?
    private var signatures: [String: String] = [:]

    init(directory: URL, includes: @escaping (URL) -> Bool, onFile: @escaping (URL, Date) -> Void) {
        self.directory = directory
        self.includes = includes
        self.onFile = onFile
    }

    func start() {
        scan()
        let descriptor = open(directory.path, O_EVTONLY)
        if descriptor >= 0 {
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: descriptor,
                eventMask: [.write, .rename, .delete],
                queue: .main
            )
            source.setEventHandler { [weak self] in self?.scan() }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            self.source = source
        }
        timer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            self?.scan()
        }
    }

    func stop() {
        source?.cancel()
        source = nil
        timer?.invalidate()
        timer = nil
    }

    private func scan() {
        let keys: [URLResourceKey] = [
            .contentModificationDateKey,
            .fileSizeKey,
            .isHiddenKey
        ]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else { return }

        var current: [String: String] = [:]
        for url in urls where includes(url) {
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            let modified = values.contentModificationDate ?? .distantPast
            let signature = "\(values.fileSize ?? 0)-\(modified.timeIntervalSince1970)"
            current[url.path] = signature
            if signatures[url.path] == signature {
                onFile(url, modified)
            }
        }
        signatures = current
    }
}
