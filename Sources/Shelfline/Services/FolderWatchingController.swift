import AppKit

final class FolderWatchingController {
    private let store: ShelfStore
    private let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "tiff", "bmp", "heic", "webp"]
    private var downloadsWatcher: FolderWatcher?
    private var screenshotsWatcher: FolderWatcher?
    private var clipboardWatcher: ClipboardWatcher?
    private var watchedFolderWatchers: [String: FolderWatcher] = [:]

    var watchedFolderPaths: [String] {
        UserDefaults.standard.stringArray(forKey: "watchedFolderPaths") ?? []
    }

    init(store: ShelfStore) {
        self.store = store
    }

    func start() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let downloads = home.appendingPathComponent("Downloads", isDirectory: true)
        downloadsWatcher = FolderWatcher(directory: downloads, includes: { _ in true }) { [weak self] url, date in
            self?.addStandardFile(url: url, date: date, origin: .downloads)
        }
        downloadsWatcher?.start()

        let desktop = home.appendingPathComponent("Desktop", isDirectory: true)
        screenshotsWatcher = FolderWatcher(directory: desktop, includes: { [weak self] url in
            let name = url.lastPathComponent.lowercased()
            let isScreenshot = name.hasPrefix("screenshot") || name.hasPrefix("screen shot") || name.hasPrefix("截屏")
            return isScreenshot && (self?.imageExtensions.contains(url.pathExtension.lowercased()) ?? false)
        }) { [weak self] url, date in
            self?.store.addFile(url: url, kind: .image, origin: .screenshot, date: date)
        }
        screenshotsWatcher?.start()

        clipboardWatcher = ClipboardWatcher { [weak self] url in
            self?.store.addFile(url: url, kind: .image, origin: .clipboard, sessionOnly: true)
        }
        clipboardWatcher?.start()

        for path in watchedFolderPaths {
            startWatchedFolder(path: path, save: false)
        }
    }

    func stop() {
        downloadsWatcher?.stop()
        screenshotsWatcher?.stop()
        clipboardWatcher?.stop()
        watchedFolderWatchers.values.forEach { $0.stop() }
    }

    func addWatchedFolders(at urls: [URL]) {
        for url in urls {
            startWatchedFolder(path: url.path, save: true)
        }
    }

    func removeWatchedFolder(atPath path: String) {
        watchedFolderWatchers[path]?.stop()
        watchedFolderWatchers[path] = nil
        saveWatchedFolderPaths()
    }

    private func addStandardFile(url: URL, date: Date, origin: ShelfItemOrigin) {
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey]) else { return }
        let isApplication = url.pathExtension.lowercased() == "app"
        let isImage = imageExtensions.contains(url.pathExtension.lowercased())
        let kind: ShelfItemKind = isApplication ? .application : (values.isDirectory == true ? .folder : (isImage ? .image : .file))
        store.addFile(url: url, kind: kind, origin: origin, date: date)
    }

    private func saveWatchedFolderPaths() {
        UserDefaults.standard.set(Array(watchedFolderWatchers.keys).sorted(), forKey: "watchedFolderPaths")
    }

    private func startWatchedFolder(path: String, save: Bool) {
        guard watchedFolderWatchers[path] == nil else { return }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        let watcher = FolderWatcher(directory: directory, includes: { _ in true }) { [weak self] url, date in
            self?.addStandardFile(url: url, date: date, origin: .watched)
        }
        watchedFolderWatchers[path] = watcher
        watcher.start()
        if save { saveWatchedFolderPaths() }
    }
}
