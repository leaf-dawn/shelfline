import AppKit

final class CardContainerView: NSView {
    var onAction: ((CardMenuAction) -> Void)?
    var onRequestPanelHeight: ((CGFloat) -> Void)?

    private let store: ShelfStore
    private let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "tiff", "bmp", "heic", "webp"]
    private var isReceivingDrag = false
    private var reorderID: ShelfItem.ID?
    private var reorderGrabOffset: CGFloat = 0
    /// 拖拽开始时各卡的中心，作为“原位”：邻卡被推开后能随拖拽卡远离而弹回。
    private var reorderHomes: [CardLayoutEngine.Box] = []
    private var mergeTargetID: ShelfItem.ID?
    private var hintLabel: NSTextField?
    private var hasLoadedCards = false

    var filter = CardFilter() {
        didSet {
            guard filter != oldValue else { return }
            applyFilter()
        }
    }

    private(set) var selectedID: ShelfItem.ID?

    var selectedItem: ShelfItem? {
        selectedID.flatMap { store.item(id: $0) }
    }

    init(store: ShelfStore) {
        self.store = store
        super.init(frame: NSRect(x: 0, y: 0, width: 900, height: CardMetrics.panelHeight))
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

        let ropeY = CardMetrics.ropeY(for: bounds.height)
        let rope = NSBezierPath()
        rope.move(to: NSPoint(x: 24, y: ropeY))
        rope.curve(
            to: NSPoint(x: bounds.width - 24, y: ropeY),
            controlPoint1: NSPoint(x: bounds.width * 0.3, y: ropeY - 6),
            controlPoint2: NSPoint(x: bounds.width * 0.7, y: ropeY - 6)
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
        highlight.move(to: NSPoint(x: 25, y: ropeY + 1))
        highlight.curve(
            to: NSPoint(x: bounds.width - 25, y: ropeY + 1),
            controlPoint1: NSPoint(x: bounds.width * 0.3, y: ropeY - 5),
            controlPoint2: NSPoint(x: bounds.width * 0.7, y: ropeY - 5)
        )
        highlight.lineWidth = 0.9
        NSColor.white.withAlphaComponent(0.35).setStroke()
        highlight.stroke()
    }

    func beginReorder(id: ShelfItem.ID, at point: NSPoint, allowsMerge: Bool = false) {
        guard let dragged = cardView(for: id) else { return }
        reorderID = id
        reorderHomes = layoutBoxes()
        reorderGrabOffset = point.x - dragged.frame.midX
        updateReorder(id: id, at: point, allowsMerge: allowsMerge)
    }

    func updateReorder(id: ShelfItem.ID, at point: NSPoint, allowsMerge: Bool = false) {
        guard reorderID == id, let dragged = cardView(for: id) else { return }
        let size = dragged.frame.size
        let desired = clampedCenter(point.x - reorderGrabOffset)
        let y = CardMetrics.cardY(for: bounds.height, cardHeight: size.height)

        if allowsMerge {
            dragged.frame = NSRect(x: desired - size.width / 2, y: y, width: size.width, height: size.height)
            for item in store.visibleItems where item.id != id {
                cardView(for: item.id)?.frame = frame(for: item, center: storedCenter(for: item))
            }
            addSubview(dragged)
            updateMergeTarget(id, draggedFrame: dragged.frame)
            return
        }

        let boxes = reorderHomes.map { box in
            box.id == id
                ? CardLayoutEngine.Box(id: box.id, width: size.width, center: desired)
                : box
        }
        let layout = CardLayoutEngine.dragging(
            boxes,
            activeID: id,
            activeCenter: desired,
            within: closedLayoutRange,
            gap: layoutGap
        )
        dragged.frame = NSRect(
            x: layout.activeCenter - size.width / 2,
            y: y,
            width: size.width,
            height: size.height
        )
        addSubview(dragged)
        for item in store.visibleItems where item.id != id {
            guard let center = layout.positions[item.id] else { continue }
            cardView(for: item.id)?.frame = frame(for: item, center: center)
        }
        updateMergeTarget(nil, draggedFrame: dragged.frame)
    }

    func finishReorder(id: ShelfItem.ID, merge: Bool = false) {
        guard reorderID == id else { return }
        let target = merge ? mergeTargetID : nil
        reorderID = nil
        reorderGrabOffset = 0
        reorderHomes = []
        clearMergeAppearance()

        if let target {
            store.mergeItem(id: id, onto: target)
            return
        }

        let centers = CardLayoutEngine.settled(currentBoxes(), within: closedLayoutRange, gap: layoutGap)
        applyCenters(centers, animated: true, persist: true)
    }

    func cancelReorder() {
        let activeID = reorderID
        reorderID = nil
        reorderGrabOffset = 0
        reorderHomes = []
        clearMergeAppearance()
        if let activeID,
           let item = store.item(id: activeID),
           let card = cardView(for: activeID) {
            card.frame = frame(for: item, center: storedCenter(for: item))
        }
        settleLayout(animated: false, persist: false)
    }

    private func updateMergeTarget(_ sourceID: ShelfItem.ID?, draggedFrame: NSRect?) {
        var target: ShelfItem?
        if let sourceID, let draggedFrame {
            let point = NSPoint(x: draggedFrame.midX, y: draggedFrame.midY)
            target = store.visibleItems.first { item in
                guard item.id != sourceID, let card = cardView(for: item.id) else { return false }
                return card.frame.insetBy(dx: -8, dy: -8).contains(point)
            }
        }
        mergeTargetID = target?.id
        for case let card as ShelfCardView in subviews {
            let highlighted = card.shelfItemID == mergeTargetID
            card.layer?.borderWidth = highlighted ? 2.5 : 0.8
            card.layer?.borderColor = highlighted ? NSColor.controlAccentColor.cgColor : NSColor.white.withAlphaComponent(0.65).cgColor
        }
    }

    private func clearMergeAppearance() {
        mergeTargetID = nil
        updateMergeTarget(nil, draggedFrame: nil)
    }

    private let layoutGap = DesignTokens.Spacing.cardGap

    private var layoutRange: (minimum: CGFloat, maximum: CGFloat) {
        let minimum = CardMetrics.edgeMargin
        return (minimum, max(minimum, bounds.width - CardMetrics.edgeMargin))
    }

    private var closedLayoutRange: ClosedRange<CGFloat> {
        layoutRange.minimum...layoutRange.maximum
    }

    private func clampedCenter(_ x: CGFloat) -> CGFloat {
        min(layoutRange.maximum, max(layoutRange.minimum, x))
    }

    private func normalizedPosition(for x: CGFloat) -> Double {
        let range = layoutRange
        guard range.maximum > range.minimum else { return 0.5 }
        return Double((clampedCenter(x) - range.minimum) / (range.maximum - range.minimum))
    }

    private func storedCenter(for item: ShelfItem) -> CGFloat {
        let range = layoutRange
        guard let position = item.normalizedX else {
            return range.minimum + 0.5 * (range.maximum - range.minimum)
        }
        return range.minimum + CGFloat(position) * (range.maximum - range.minimum)
    }

    private func frame(for item: ShelfItem, center: CGFloat) -> NSRect {
        let size = CardMetrics.size(for: item)
        return NSRect(
            x: center - size.width / 2,
            y: CardMetrics.cardY(for: bounds.height, cardHeight: size.height),
            width: size.width,
            height: size.height
        )
    }

    private func frameForItem(_ item: ShelfItem) -> NSRect {
        frame(for: item, center: storedCenter(for: item))
    }

    private func layoutBoxes() -> [CardLayoutEngine.Box] {
        store.visibleItems.map { item in
            CardLayoutEngine.Box(
                id: item.id,
                width: CardMetrics.size(for: item).width,
                center: storedCenter(for: item)
            )
        }
    }

    private func currentBoxes() -> [CardLayoutEngine.Box] {
        store.visibleItems.compactMap { item in
            guard let card = cardView(for: item.id) else { return nil }
            return CardLayoutEngine.Box(
                id: item.id,
                width: CardMetrics.size(for: item).width,
                center: card.frame.midX
            )
        }
    }

    private func requiredCanvasWidth(visibleWidth: CGFloat) -> CGFloat {
        let boxes = store.visibleItems.map {
            CardLayoutEngine.Box(id: $0.id, width: CardMetrics.size(for: $0).width, center: 0)
        }
        let rowWidth = layoutGap > 0
            ? CardLayoutEngine.requiredWidth(boxes, gap: layoutGap)
            : 0
        return max(visibleWidth, max(CardMetrics.designCanvasWidth, rowWidth + CardMetrics.edgeMargin * 2))
    }

    private func applyCenters(
        _ centers: [ShelfItem.ID: CGFloat],
        animated: Bool,
        persist: Bool
    ) {
        let canAnimate = animated && window != nil
        let frames = store.visibleItems.compactMap { item -> (ShelfCardView, NSRect)? in
            guard let center = centers[item.id], let card = cardView(for: item.id) else { return nil }
            return (card, frame(for: item, center: center))
        }
        guard !frames.isEmpty else { return }

        if canAnimate {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                for (card, target) in frames {
                    card.animator().frame = target
                }
            }
        } else {
            for (card, target) in frames {
                card.frame = target
            }
        }

        guard persist else { return }
        var positions: [ShelfItem.ID: Double] = [:]
        for item in store.visibleItems {
            guard let center = centers[item.id] else { continue }
            let normalized = normalizedPosition(for: center)
            if let current = item.normalizedX, abs(normalized - current) < 0.0005 { continue }
            positions[item.id] = normalized
        }
        if !positions.isEmpty {
            store.setNormalizedPositions(positions)
        }
    }

    private func settleLayout(animated: Bool, persist: Bool = true) {
        guard reorderID == nil else { return }
        let centers = CardLayoutEngine.settled(layoutBoxes(), within: closedLayoutRange, gap: layoutGap)
        applyCenters(centers, animated: animated, persist: persist)
    }

    private func cardView(for id: ShelfItem.ID) -> ShelfCardView? {
        subviews.compactMap { $0 as? ShelfCardView }.first { $0.shelfItemID == id }
    }

    private var contentRequiredHeight: CGFloat {
        let tallest = store.visibleItems.map { CardMetrics.size(for: $0).height }.max() ?? CardMetrics.height
        return CardMetrics.panelHeight(forCardHeight: tallest)
    }

    private func syncPanelHeightIfNeeded() {
        let required = contentRequiredHeight
        let clipHeight = superview?.bounds.height ?? required
        guard abs(clipHeight - required) > 0.5 else { return }
        onRequestPanelHeight?(required)
    }

    func updateViewport() {
        let items = store.visibleItems
        let visibleWidth = superview?.bounds.width ?? 900
        let requiredWidth = requiredCanvasWidth(visibleWidth: visibleWidth)
        let requiredHeight = contentRequiredHeight
        let sizeChanged = abs(frame.width - requiredWidth) > 0.5 || abs(frame.height - requiredHeight) > 0.5
        if sizeChanged {
            frame = NSRect(x: 0, y: 0, width: requiredWidth, height: requiredHeight)
        }
        if let clip = superview as? NSClipView {
            let targetY = max(0, frame.height - clip.bounds.height)
            if abs(clip.bounds.origin.y - targetY) > 0.5 {
                clip.setBoundsOrigin(NSPoint(x: clip.bounds.origin.x, y: targetY))
            }
        }
        syncPanelHeightIfNeeded()

        for item in items where reorderID != item.id {
            cardView(for: item.id)?.frame = frameForItem(item)
        }
        if reorderID == nil {
            settleLayout(animated: false, persist: false)
        }
        hintLabel?.frame.origin.x = bounds.midX - 170
        if sizeChanged { needsDisplay = true }
    }

    func beginEditing(itemID: ShelfItem.ID) {
        cardView(for: itemID)?.beginNoteEditing()
    }

    func beginAddingTodo(itemID: ShelfItem.ID) {
        cardView(for: itemID)?.addTodoRow()
    }

    // MARK: - Filter & keyboard selection

    private var matchedIDs: Set<ShelfItem.ID> {
        Set(store.visibleItems.filter { filter.matches($0) }.map(\.id))
    }

    func applyFilter() {
        let matched = matchedIDs
        for case let card as ShelfCardView in subviews {
            card.setFilteredOut(filter.isActive && !matched.contains(card.shelfItemID))
        }
        if let selectedID, !matched.contains(selectedID) {
            selectItem(id: nil)
        }
        needsDisplay = true
    }

    func selectItem(id: ShelfItem.ID?) {
        selectedID = id
        for case let card as ShelfCardView in subviews {
            card.setKeyboardSelected(card.shelfItemID == id)
        }
        if let id { revealItem(id: id) }
    }

    @discardableResult
    func selectNext(forward: Bool) -> Bool {
        let ordered = store.visibleItems
            .filter { filter.matches($0) }
            .sorted { (cardView(for: $0.id)?.frame.midX ?? 0) < (cardView(for: $1.id)?.frame.midX ?? 0) }
        guard !ordered.isEmpty else { return false }
        guard let current = selectedID.flatMap({ id in ordered.firstIndex { $0.id == id } }) else {
            selectItem(id: (forward ? ordered.first : ordered.last)?.id)
            return true
        }
        let next = (current + (forward ? 1 : -1) + ordered.count) % ordered.count
        selectItem(id: ordered[next].id)
        return true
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
            reorderHomes = []
        }
        if let selectedID, !itemIDs.contains(selectedID) {
            self.selectedID = nil
        }

        hintLabel?.removeFromSuperview()
        hintLabel = nil

        let visibleWidth = superview?.bounds.width ?? 900
        let requiredWidth = requiredCanvasWidth(visibleWidth: visibleWidth)
        frame = NSRect(x: 0, y: 0, width: requiredWidth, height: contentRequiredHeight)
        syncPanelHeightIfNeeded()

        for item in items {
            let card: ShelfCardView
            if let existingCard = existing[item.id] {
                card = existingCard
                card.refresh(with: item)
            } else {
                card = ShelfCardView(item: item, store: store)
                containerAdd(card)
            }
            if reorderID != item.id {
                card.frame = frameForItem(item)
            }
        }

        if reorderID == nil {
            settleLayout(animated: false, persist: addedItem != nil)
        }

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
        applyFilter()
        if let selectedID { selectItem(id: selectedID) }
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

    @objc func showNewCardMenu(_ sender: NSButton) {
        let menu = NSMenu()
        for (title, action) in [
            ("新建便签", #selector(newNote)),
            ("新建待办事项", #selector(newTodo)),
            ("添加链接…", #selector(addLink)),
            ("添加应用…", #selector(addApplication)),
            ("添加最近文件卡片", #selector(addRecentFilesCard)),
            ("搜索与归档…", #selector(openLibrary)),
            ("日历历史…", #selector(openCalendar))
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

    @objc private func addLink() {
        onAction?(.addLink)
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

    @objc private func openCalendar() {
        onAction?(.openCalendar)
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
            if let text = sender.draggingPasteboard.string(forType: .string),
               let webURL = QuickCaptureController.webURL(from: text) {
                store.addLink(url: webURL)
                return true
            }
            return false
        }
        if urls.isEmpty,
           let text = sender.draggingPasteboard.string(forType: .string),
           let webURL = QuickCaptureController.webURL(from: text) {
            store.addLink(url: webURL)
            return true
        }
        for url in urls {
            if let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
                store.addLink(url: url)
                continue
            }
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
