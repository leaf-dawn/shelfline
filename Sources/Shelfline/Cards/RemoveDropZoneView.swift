import AppKit

final class RemoveDropZoneView: NSView {
    private let store: ShelfStore

    init(store: ShelfStore) {
        self.store = store
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.borderWidth = 1.5
        layer?.borderColor = NSColor.systemRed.withAlphaComponent(0.55).cgColor
        layer?.backgroundColor = NSColor.systemRed.withAlphaComponent(0.16).cgColor
        registerForDraggedTypes([.fileURL, .string])

        let icon = NSImageView(image: NSImage(systemSymbolName: "trash", accessibilityDescription: "取下")!)
        icon.frame = NSRect(x: 46, y: 63, width: 40, height: 40)
        icon.contentTintColor = .systemRed
        addSubview(icon)
        let label = NSTextField(labelWithString: "拖到这里取下")
        label.frame = NSRect(x: 8, y: 27, width: 116, height: 22)
        label.alignment = .center
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = .systemRed
        addSubview(label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        layer?.backgroundColor = NSColor.systemRed.withAlphaComponent(0.34).cgColor
        return .delete
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        layer?.backgroundColor = NSColor.systemRed.withAlphaComponent(0.16).cgColor
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        layer?.backgroundColor = NSColor.systemRed.withAlphaComponent(0.16).cgColor
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pasteboard = sender.draggingPasteboard
        var item: ShelfItem?
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL], let url = urls.first {
            item = store.items.first {
                $0.path == url.path || ($0.kind == .link && $0.path == url.absoluteString)
            }
        } else if let text = pasteboard.string(forType: .string) {
            item = store.items.first {
                ($0.kind == .note && $0.text == text)
                    || ($0.kind == .todo && $0.todoText == text)
                    || ($0.kind == .link && $0.path == text)
                    || $0.kind == .recentFiles
            }
        }
        guard let item else { return false }
        store.remove(id: item.id)
        return true
    }
}
