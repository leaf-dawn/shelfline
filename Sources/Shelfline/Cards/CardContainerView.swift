import AppKit

final class CardContainerView: NSView {
    var onAction: ((CardMenuAction) -> Void)?

    private let store: ShelfStore
    private let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "tiff", "bmp", "heic", "webp"]
    private var isReceivingDrag = false
    private var reorderID: ShelfItem.ID?
    private var reorderGrabOffset: CGFloat = 0
    private var plusButton: NSButton?
    private var hintLabel: NSTextField?
    private var hasLoadedCards = false

    init(store: ShelfStore) {
        self.store = store
        super.init(frame: NSRect(x: 0, y: 0, width: 900, height: 220))
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        if isReceivingDrag {
            let highlight = NSBezierPath(roundedRect: bounds.insetBy(dx: 12, dy: 12), xRadius: 22, yRadius: 22)
            NSColor.controlAccentColor.withAlphaComponent(0.13).setFill()
            highlight.fill()
            NSColor.controlAccentColor.withAlphaComponent(0.5).setStroke()
            highlight.lineWidth = 1.5
            highlight.stroke()
        }

        let rope = NSBezierPath()
        rope.move(to: NSPoint(x: 24, y: 182))
        rope.curve(
            to: NSPoint(x: bounds.width - 24, y: 182),
            controlPoint1: NSPoint(x: bounds.width * 0.3, y: 176),
            controlPoint2: NSPoint(x: bounds.width * 0.7, y: 176)
        )
        rope.lineWidth = 3.2
        rope.lineCapStyle = .round

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = 3
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.set()
        AppearanceController.shared.ropeColor.setStroke()
        rope.stroke()
        NSGraphicsContext.restoreGraphicsState()

        let highlight = NSBezierPath()
        highlight.move(to: NSPoint(x: 25, y: 183))
        highlight.curve(
            to: NSPoint(x: bounds.width - 25, y: 183),
            controlPoint1: NSPoint(x: bounds.width * 0.3, y: 177),
            controlPoint2: NSPoint(x: bounds.width * 0.7, y: 177)
        )
        highlight.lineWidth = 0.9
        NSColor.white.withAlphaComponent(0.35).setStroke()
        highlight.stroke()
    }

    func beginReorder(id: ShelfItem.ID, at point: NSPoint) {
        guard let dragged = cardView(for: id) else { return }
        reorderID = id
        reorderGrabOffset = point.x - dragged.frame.midX
        updateReorder(id: id, at: point)
    }

    func updateReorder(id: ShelfItem.ID, at point: NSPoint) {
        guard reorderID == id, let dragged = cardView(for: id) else { return }
        let center = clampedCenter(point.x - reorderGrabOffset)
        dragged.frame = NSRect(x: center - 62, y: 28, width: 124, height: 142)
        addSubview(dragged)
    }

    func finishReorder(id: ShelfItem.ID) {
        guard reorderID == id, let dragged = cardView(for: id) else { return }
        let position = normalizedPosition(for: dragged.frame.midX)
        let target = store.visibleItems
            .filter { $0.id != id }
            .map { ($0, abs(frameForItem($0, index: 0, count: 1).midX - dragged.frame.midX)) }
            .filter { $0.1 <= 28 }
            .min { $0.1 < $1.1 }
        reorderID = nil
        reorderGrabOffset = 0
        if let target {
            store.mergeItem(id: id, onto: target.0.id)
        } else {
            store.moveItem(id: id, toNormalizedX: position, notify: false)
        }
    }

    func cancelReorder() {
        reorderID = nil
        reorderGrabOffset = 0
        let items = store.visibleItems
        for (index, item) in items.enumerated() {
            cardView(for: item.id)?.animator().frame = frameForItem(item, index: index, count: items.count)
        }
    }

    private var layoutRange: (minimum: CGFloat, maximum: CGFloat) {
        let minimum: CGFloat = 94
        return (minimum, max(minimum, bounds.width - 94))
    }

    private func clampedCenter(_ x: CGFloat) -> CGFloat {
        min(layoutRange.maximum, max(layoutRange.minimum, x))
    }

    private func normalizedPosition(for x: CGFloat) -> Double {
        let range = layoutRange
        guard range.maximum > range.minimum else { return 0.5 }
        return Double((clampedCenter(x) - range.minimum) / (range.maximum - range.minimum))
    }

    private func frameForItem(_ item: ShelfItem, index: Int, count: Int) -> NSRect {
        let range = layoutRange
        let center: CGFloat
        if let position = item.normalizedX {
            center = range.minimum + CGFloat(position) * (range.maximum - range.minimum)
        } else {
            center = range.minimum + 0.5 * (range.maximum - range.minimum)
        }
        return NSRect(x: center - 62, y: 28, width: 124, height: 142)
    }

    private func cardView(for id: ShelfItem.ID) -> ShelfCardView? {
        subviews.compactMap { $0 as? ShelfCardView }.first { $0.shelfItemID == id }
    }

    func updateViewport() {
        let items = store.visibleItems
        let visibleWidth = superview?.bounds.width ?? 900
        let requiredWidth = max(visibleWidth, 2400)
        guard abs(frame.width - requiredWidth) > 0.5 else { return }
        frame = NSRect(x: 0, y: 0, width: requiredWidth, height: 220)

        for (index, item) in items.enumerated() {
            cardView(for: item.id)?.frame = frameForItem(item, index: index, count: items.count)
        }
        plusButton?.frame.origin.x = bounds.width - 88
        hintLabel?.frame.origin.x = bounds.midX - 170
        needsDisplay = true
    }

    func reloadCards() {
        let items = store.visibleItems
        let itemIDs = Set(items.map(\.id))
        let existing = Dictionary(uniqueKeysWithValues: subviews.compactMap { view in
            (view as? ShelfCardView).map { ($0.shelfItemID, $0) }
        })
        let addedItem = hasLoadedCards ? items.last(where: { existing[$0.id] == nil }) : nil
        for (id, card) in existing where !itemIDs.contains(id) {
            card.removeFromSuperview()
        }
        if let activeID = reorderID, !itemIDs.contains(activeID) {
            reorderID = nil
        }

        plusButton?.removeFromSuperview()
        hintLabel?.removeFromSuperview()
        plusButton = nil
        hintLabel = nil

        let visibleWidth = superview?.bounds.width ?? 900
        let requiredWidth = max(visibleWidth, 2400)
        frame = NSRect(x: 0, y: 0, width: requiredWidth, height: 220)

        for (index, item) in items.enumerated() {
            let card: ShelfCardView
            if let existingCard = existing[item.id] {
                card = existingCard
                card.refresh(with: item)
            } else {
                card = ShelfCardView(item: item, store: store)
                containerAdd(card)
            }
            if reorderID != item.id {
                card.frame = frameForItem(item, index: index, count: items.count)
            }
        }

        let plus = NSButton(title: "+", target: self, action: #selector(showNewCardMenu(_:)))
        plus.frame = NSRect(x: bounds.width - 88, y: 72, width: 56, height: 56)
        plus.font = .systemFont(ofSize: 27, weight: .light)
        plus.bezelStyle = .circular
        plus.wantsLayer = true
        plus.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.2).cgColor
        plus.layer?.borderColor = NSColor.white.withAlphaComponent(0.45).cgColor
        plus.layer?.borderWidth = 1
        plus.toolTip = "新建卡片"
        plusButton = plus
        containerAdd(plus)

        if items.isEmpty {
            let hint = NSTextField(labelWithString: "拖入文件或应用，点击 + 新建卡片")
            hint.frame = NSRect(x: bounds.midX - 170, y: 91, width: 340, height: 24)
            hint.textColor = NSColor.white.withAlphaComponent(0.82)
            hint.font = .systemFont(ofSize: 13, weight: .medium)
            hintLabel = hint
            containerAdd(hint)
        }

        needsDisplay = true
        hasLoadedCards = true
        if let addedItem { revealItem(id: addedItem.id) }
    }

    func revealItem(id: ShelfItem.ID) {
        guard let card = cardView(for: id), let clip = superview as? NSClipView else { return }
        guard !clip.bounds.contains(card.frame) else { return }
        let maximum = max(0, frame.width - clip.bounds.width)
        var origin = clip.bounds.origin
        origin.x = min(maximum, max(0, card.frame.midX - clip.bounds.width / 2))
        clip.setBoundsOrigin(origin)
        enclosingScrollView?.reflectScrolledClipView(clip)
    }

    private func containerAdd(_ view: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = true
        addSubview(view)
    }

    @objc private func showNewCardMenu(_ sender: NSButton) {
        let menu = NSMenu()
        for (title, action) in [
            ("新建便签", #selector(newNote)),
            ("新建待办事项", #selector(newTodo)),
            ("添加应用…", #selector(addApplication)),
            ("添加最近文件卡片", #selector(addRecentFilesCard)),
            ("搜索与归档…", #selector(openLibrary))
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 6), in: sender)
    }

    @objc private func newNote() {
        onAction?(.newNote)
    }

    @objc private func newTodo() {
        onAction?(.newTodo)
    }

    @objc private func addApplication() {
        onAction?(.addApplication)
    }

    @objc private func addRecentFilesCard() {
        onAction?(.addRecentFilesCard)
    }

    @objc private func openLibrary() {
        onAction?(.openLibrary)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        isReceivingDrag = true
        needsDisplay = true
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        isReceivingDrag = false
        needsDisplay = true
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        isReceivingDrag = false
        needsDisplay = true
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        isReceivingDrag = false
        needsDisplay = true
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] else {
            return false
        }
        for url in urls {
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
            let isDirectory = values?.isDirectory == true
            let isApplication = url.pathExtension.lowercased() == "app"
            let isImage = imageExtensions.contains(url.pathExtension.lowercased())
            let kind: ShelfItemKind = isApplication ? .application : (isDirectory ? .folder : (isImage ? .image : .file))
            store.addFile(url: url, kind: kind, origin: .manual)
        }
        return !urls.isEmpty
    }
}
