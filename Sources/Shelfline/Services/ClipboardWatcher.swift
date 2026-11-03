import AppKit

final class ClipboardWatcher {
    private let onImage: (URL) -> Void
    private var timer: Timer?
    private var changeCount = NSPasteboard.general.changeCount
    private let directory: URL

    init(onImage: @escaping (URL) -> Void) {
        self.onImage = onImage
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("ShelflineClipboard", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.check()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func check() {
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != changeCount else { return }
        changeCount = pasteboard.changeCount

        let types = Set(pasteboard.types ?? [])
        let privateTypes: Set<NSPasteboard.PasteboardType> = [
            NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"),
            NSPasteboard.PasteboardType("com.agilebits.onepassword")
        ]
        guard types.isDisjoint(with: privateTypes), !types.contains(.fileURL),
              let image = NSImage(pasteboard: pasteboard),
              let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else { return }

        let url = directory.appendingPathComponent("Clipboard-\(UUID().uuidString).png")
        do {
            try png.write(to: url)
            onImage(url)
        } catch {
            return
        }
    }
}
