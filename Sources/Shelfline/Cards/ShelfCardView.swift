import AppKit
import QuickLookThumbnailing

final class ShelfCardView: NSView, NSDraggingSource {
    var shelfItemID: ShelfItem.ID { itemID }

    private let itemID: ShelfItem.ID
    private let store: ShelfStore
    private let actions: ShelfCardActionController
    private let imageView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let removeButton = NSButton()
    private let pinIndicator = NSView()
    private let stackLabel = NSTextField(labelWithString: "")
    private let previousPageButton = NSButton(title: "‹", target: nil, action: nil)
    private let nextPageButton = NSButton(title: "›", target: nil, action: nil)
    private var excerptLabel: NSTextField?
    private var trackingArea: NSTrackingArea?
    private var renderedKind: ShelfItemKind
    private var renderedPath: String?
    private enum DragMode { case reorder, external }
    private var didDrag = false
    private var dragMode: DragMode?
    private var clickTimer: Timer?
    private var hasArrived = false
    private var isHovering = false
    private var mouseDownPoint = NSPoint.zero
    private let baseTilt: CGFloat

    init(item: ShelfItem, store: ShelfStore) {
        itemID = item.id
        self.store = store
        actions = ShelfCardActionController(itemID: item.id, store: store)
        renderedKind = item.kind
        renderedPath = item.path
        let tilts: [CGFloat] = [-0.022, 0.014, -0.01, 0.02, 0.006]
        baseTilt = tilts[abs(item.id.uuidString.hashValue) % tilts.count]
        super.init(frame: NSRect(x: 0, y: 0, width: 124, height: 142))
        actions.onOpenRecentFiles = { [weak self] in
            self?.containerView?.onAction?(.openRecentFiles)
        }
        wantsLayer = true
        layer?.cornerRadius = 14
        layer?.borderWidth = 0.8
        layer?.borderColor = NSColor.white.withAlphaComponent(0.65).cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.24
        layer?.shadowOffset = CGSize(width: 0, height: -5)
        layer?.shadowRadius = 10
        layer?.masksToBounds = false
        layer?.transform = CATransform3DMakeRotation(baseTilt, 0, 0, 1)
        toolTip = toolTipText(for: item)

        let color: NSColor
        switch item.kind {
        case .note: color = NSColor(calibratedRed: 1.0, green: 0.95, blue: 0.73, alpha: 1)
        case .image: color = NSColor(calibratedRed: 0.91, green: 0.95, blue: 0.99, alpha: 1)
        case .folder: color = NSColor(calibratedRed: 0.93, green: 0.95, blue: 0.99, alpha: 1)
        case .file: color = NSColor(calibratedWhite: 0.985, alpha: 1)
        case .application: color = NSColor(calibratedRed: 0.95, green: 0.93, blue: 0.99, alpha: 1)
        case .recentFiles: color = NSColor(calibratedRed: 0.90, green: 0.96, blue: 0.99, alpha: 1)
        case .todo: color = NSColor(calibratedRed: 0.91, green: 0.98, blue: 0.91, alpha: 1)
        }
        layer?.backgroundColor = color.cgColor

        imageView.frame = NSRect(x: 7, y: 47, width: 110, height: 75)
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.imageAlignment = .alignCenter
        imageView.wantsLayer = true
        imageView.layer?.cornerRadius = 10
        imageView.layer?.masksToBounds = true
        imageView.layer?.borderWidth = 0.5
        imageView.layer?.borderColor = NSColor.black.withAlphaComponent(0.08).cgColor
        addSubview(imageView)

        titleLabel.stringValue = item.title
        titleLabel.frame = NSRect(x: 10, y: 10, width: 104, height: 32)
        titleLabel.font = .systemFont(ofSize: 11.5, weight: .medium)
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.maximumNumberOfLines = 2
        titleLabel.alignment = .center
        addSubview(titleLabel)

        if item.kind == .note || item.kind == .todo || item.kind == .recentFiles {
            let excerpt = NSTextField(wrappingLabelWithString: excerptText(for: item))
            excerpt.alignment = .left
            excerpt.maximumNumberOfLines = 4
            excerptLabel = excerpt
            addSubview(excerpt)
            if item.kind == .recentFiles {
                imageView.frame = NSRect(x: 43, y: 91, width: 38, height: 32)
                imageView.layer?.borderWidth = 0
                imageView.contentTintColor = NSColor(calibratedRed: 0.18, green: 0.48, blue: 0.65, alpha: 1)
                imageView.image = NSImage(systemSymbolName: "clock.arrow.circlepath", accessibilityDescription: "最近文件")
                excerpt.frame = NSRect(x: 12, y: 47, width: 100, height: 40)
                excerpt.font = .systemFont(ofSize: 9.5)
                excerpt.textColor = .secondaryLabelColor
                excerpt.maximumNumberOfLines = 2
            } else {
                imageView.isHidden = true
                excerpt.frame = NSRect(x: 13, y: 47, width: 98, height: 75)
                excerpt.font = .systemFont(ofSize: item.kind == .todo ? 10.5 : 11.5)
                excerpt.textColor = item.kind == .todo
                    ? NSColor(calibratedRed: 0.16, green: 0.31, blue: 0.20, alpha: 1)
                    : NSColor(calibratedRed: 0.25, green: 0.22, blue: 0.15, alpha: 1)
            }
        } else {
            configureImage(for: item)
        }

        removeButton.frame = NSRect(x: 7, y: 115, width: 21, height: 21)
        removeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "取下")
        removeButton.image?.size = NSSize(width: 9, height: 9)
        removeButton.bezelStyle = .regularSquare
        removeButton.isBordered = false
        removeButton.wantsLayer = true
        removeButton.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.35).cgColor
        removeButton.layer?.cornerRadius = 10.5
        removeButton.contentTintColor = .white
        removeButton.alphaValue = 0
        removeButton.target = actions
        removeButton.action = #selector(ShelfCardActionController.remove)
        addSubview(removeButton)

        pinIndicator.frame = NSRect(x: 104, y: 120, width: 8, height: 8)
        pinIndicator.wantsLayer = true
        pinIndicator.layer?.cornerRadius = 4
        pinIndicator.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
        pinIndicator.isHidden = !item.isPinned
        addSubview(pinIndicator)

        previousPageButton.frame = NSRect(x: 8, y: 43, width: 22, height: 20)
        previousPageButton.target = self
        previousPageButton.action = #selector(previousPage)
        nextPageButton.frame = NSRect(x: 94, y: 43, width: 22, height: 20)
        nextPageButton.target = self
        nextPageButton.action = #selector(nextPage)
        for button in [previousPageButton, nextPageButton] {
            button.isBordered = false
            button.font = .systemFont(ofSize: 17, weight: .semibold)
            addSubview(button)
        }
        stackLabel.frame = NSRect(x: 42, y: 45, width: 40, height: 16)
        stackLabel.alignment = .center
        stackLabel.font = .systemFont(ofSize: 9, weight: .medium)
        addSubview(stackLabel)
        updateStackControls()
        applyAppearance(for: item)
    }

    private func toolTipText(for item: ShelfItem) -> String {
        switch item.kind {
        case .note: return "单击复制，双击编辑"
        case .todo: return "单击复制，双击编辑待办事项"
        case .recentFiles: return "单击查看最近文件"
        case .application: return "双击打开 \(item.title)"
        default: return item.title
        }
    }

    private func excerptText(for item: ShelfItem) -> String {
        switch item.kind {
        case .todo:
            return item.todoText.isEmpty ? "暂无待办事项" : item.todoText
        case .recentFiles:
            let names = store.sortedRecentFiles.prefix(3).map(\.title)
            return names.isEmpty ? "暂无最近文件" : names.joined(separator: "\n")
        default:
            return item.text ?? ""
        }
    }

    private func updateStackControls() {
        let count = store.stackCount(for: itemID)
        let hidden = count < 2
        stackLabel.isHidden = hidden
        previousPageButton.isHidden = hidden
        nextPageButton.isHidden = hidden
        stackLabel.stringValue = "\(store.stackPage(for: itemID))/\(count)"
        previousPageButton.contentTintColor = AppearanceController.shared.titleColor
        nextPageButton.contentTintColor = AppearanceController.shared.titleColor
        stackLabel.textColor = AppearanceController.shared.titleColor
    }

    @objc private func previousPage() {
        store.cycleStack(id: itemID, forward: false)
    }

    @objc private func nextPage() {
        store.cycleStack(id: itemID, forward: true)
    }

    private func applyAppearance(for item: ShelfItem) {
        let appearance = AppearanceController.shared
        layer?.backgroundColor = appearance.cardColor(for: item.kind).cgColor
        titleLabel.textColor = appearance.titleColor
        excerptLabel?.textColor = item.kind == .note || item.kind == .todo
            ? appearance.bodyTextColor(for: item.kind)
            : .secondaryLabelColor
        updateStackControls()
    }

    func refresh(with item: ShelfItem) {
        toolTip = toolTipText(for: item)
        titleLabel.stringValue = item.title
        excerptLabel?.stringValue = excerptText(for: item)
        pinIndicator.isHidden = !item.isPinned
        applyAppearance(for: item)
        guard renderedPath != item.path || renderedKind != item.kind else { return }
        renderedPath = item.path
        renderedKind = item.kind
        imageView.image = nil
        configureImage(for: item)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil, !hasArrived else { return }
        hasArrived = true
        layer?.opacity = 0

        let drop = CASpringAnimation(keyPath: "transform.translation.y")
        drop.fromValue = 44
        drop.toValue = 0
        drop.mass = 0.8
        drop.stiffness = 150
        drop.damping = 14
        drop.duration = 0.55
        layer?.add(drop, forKey: "arrival-drop")

        let swing = CABasicAnimation(keyPath: "transform.rotation.z")
        swing.fromValue = baseTilt + 0.16
        swing.toValue = baseTilt
        swing.duration = 0.55
        layer?.add(swing, forKey: "arrival-swing")

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = 0.16
        layer?.opacity = 1
        layer?.add(fade, forKey: "arrival-fade")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self,
            userInfo: nil
        )
        trackingArea = area
        addTrackingArea(area)
    }

    override func mouseEntered(with event: NSEvent) {
        isHovering = true
        NotificationCenter.default.post(name: Notification.Name.shelflineCardHoverDidChange, object: itemID.uuidString)
        updateHover()
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        NotificationCenter.default.post(name: Notification.Name.shelflineCardHoverDidChange, object: nil)
        updateHover()
    }

    private func updateHover(pressed: Bool = false) {
        let scale: CGFloat = pressed ? 0.97 : (isHovering ? 1.035 : 1)
        var transform = CATransform3DMakeRotation(isHovering ? 0 : baseTilt, 0, 0, 1)
        transform = CATransform3DScale(transform, scale, scale, 1)
        guard let layer else { return }
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = layer.presentation()?.transform ?? layer.transform
        animation.toValue = transform
        animation.duration = pressed ? 0.12 : 0.2
        layer.transform = transform
        layer.add(animation, forKey: "hover-transform")
        removeButton.animator().alphaValue = isHovering ? 1 : 0
    }

    override func draw(_ dirtyRect: NSRect) {
        if store.item(id: itemID)?.kind == .note {
            NSColor(calibratedRed: 0.35, green: 0.48, blue: 0.62, alpha: 0.15).setStroke()
            for y in stride(from: CGFloat(58), through: CGFloat(114), by: CGFloat(16)) {
                let line = NSBezierPath()
                line.move(to: NSPoint(x: 13, y: y))
                line.line(to: NSPoint(x: 111, y: y))
                line.lineWidth = 0.7
                line.stroke()
            }
        }

        let pinned = store.item(id: itemID)?.isPinned == true
        let clip = NSBezierPath(roundedRect: NSRect(x: 57, y: 126, width: 10, height: 28), xRadius: 3.5, yRadius: 3.5)
        let colors = pinned
            ? [NSColor(calibratedWhite: 0.48, alpha: 1), NSColor(calibratedWhite: 0.24, alpha: 1)]
            : [NSColor(calibratedWhite: 0.94, alpha: 1), NSColor(calibratedWhite: 0.62, alpha: 1)]
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = 3
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.set()
        NSGradient(colors: colors)?.draw(in: clip, angle: 0)
        NSGraphicsContext.restoreGraphicsState()

        NSColor.white.withAlphaComponent(0.55).setStroke()
        clip.lineWidth = 0.6
        clip.stroke()
        let slot = NSBezierPath(roundedRect: NSRect(x: 59.5, y: 136, width: 5, height: 1.5), xRadius: 0.75, yRadius: 0.75)
        NSColor.black.withAlphaComponent(0.35).setFill()
        slot.fill()
    }

    private func configureImage(for item: ShelfItem) {
        guard let url = item.url else { return }
        if item.kind == .image, let image = NSImage(contentsOf: url) {
            imageView.image = image
            return
        }
        imageView.image = NSWorkspace.shared.icon(forFile: url.path)
        guard item.kind != .application else { return }
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: 220, height: 150),
            scale: window?.backingScaleFactor ?? 2,
            representationTypes: .all
        )
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] representation, _ in
            guard let representation else { return }
            DispatchQueue.main.async {
                self?.imageView.image = NSImage(cgImage: representation.cgImage, size: .zero)
            }
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount > 1 {
            clickTimer?.invalidate()
            clickTimer = nil
        }
        mouseDownPoint = convert(event.locationInWindow, from: nil)
        didDrag = false
        dragMode = nil
        updateHover(pressed: true)
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragMode != .external, let item = store.item(id: itemID) else { return }
        let point = convert(event.locationInWindow, from: nil)
        if !didDrag {
            guard hypot(point.x - mouseDownPoint.x, point.y - mouseDownPoint.y) > 4 else { return }
            didDrag = true
            dragMode = .reorder
            clickTimer?.invalidate()
            clickTimer = nil
            NotificationCenter.default.post(name: Notification.Name.shelflineCardReorderDidBegin, object: nil)
            containerView?.beginReorder(id: itemID, at: containerView?.convert(point, from: self) ?? point)
        }

        let containerPoint = containerView?.convert(point, from: self) ?? point
        if let container = containerView,
           containerPoint.y < -18 || containerPoint.y > container.bounds.height + 18 {
            startExternalDrag(with: event, item: item)
        } else {
            containerView?.updateReorder(id: itemID, at: containerPoint)
        }
    }

    private func startExternalDrag(with event: NSEvent, item: ShelfItem) {
        containerView?.cancelReorder()
        dragMode = .external
        let draggingItem = NSDraggingItem(pasteboardWriter: actions.pasteboardWriter(for: item))
        var image = NSImage(size: bounds.size)
        if let representation = bitmapImageRepForCachingDisplay(in: bounds) {
            cacheDisplay(in: bounds, to: representation)
            if let cgImage = representation.cgImage {
                image = NSImage(cgImage: cgImage, size: bounds.size)
            }
        }
        draggingItem.setDraggingFrame(bounds, contents: image)
        let session = beginDraggingSession(with: [draggingItem], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    private var containerView: CardContainerView? {
        var ancestor = superview
        while let view = ancestor {
            if let container = view as? CardContainerView { return container }
            ancestor = view.superview
        }
        return nil
    }

    override func mouseUp(with event: NSEvent) {
        updateHover()
        if didDrag, dragMode == .reorder {
            containerView?.finishReorder(id: itemID)
            NotificationCenter.default.post(name: Notification.Name.shelflineCardReorderDidEnd, object: nil)
            didDrag = false
            dragMode = nil
            return
        }
        guard !didDrag, let item = store.item(id: itemID) else { return }
        if event.clickCount >= 2 {
            clickTimer?.invalidate()
            clickTimer = nil
            switch item.kind {
            case .note: actions.editNote()
            case .todo: actions.editTodo()
            case .recentFiles: actions.openRecentFiles()
            default: actions.open()
            }
            return
        }
        clickTimer?.invalidate()
        let timer = Timer(timeInterval: NSEvent.doubleClickInterval, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.clickTimer = nil
            if item.kind == .recentFiles {
                self.actions.openRecentFiles()
            } else {
                self.actions.copyContent()
                self.showCopyFeedback()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        clickTimer = timer
    }

    private func showCopyFeedback() {
        let badge = NSImageView(image: NSImage(systemSymbolName: "checkmark", accessibilityDescription: "已复制")!)
        badge.frame = NSRect(x: 96, y: 114, width: 22, height: 22)
        badge.contentTintColor = .white
        badge.wantsLayer = true
        badge.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.9).cgColor
        badge.layer?.cornerRadius = 11
        badge.alphaValue = 0
        addSubview(badge)
        badge.animator().alphaValue = 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.18
                badge.animator().alphaValue = 0
            }, completionHandler: {
                badge.removeFromSuperview()
            })
        }
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        NotificationCenter.default.post(name: Notification.Name.shelflineCardDragDidBegin, object: nil)
        animator().alphaValue = 0.45
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        NotificationCenter.default.post(name: .shelflineCardDragDidEnd, object: nil)
        NotificationCenter.default.post(name: .shelflineCardReorderDidEnd, object: nil)
        animator().alphaValue = 1
        didDrag = false
        dragMode = nil
        if operation.contains(.move) || operation.contains(.delete) {
            store.remove(id: itemID)
        }
        updateHover()
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? [.copy, .delete] : [.copy, .move, .delete]
    }

    override func pressureChange(with event: NSEvent) {
        guard event.stage == 2, !didDrag, let url = store.item(id: itemID)?.url else { return }
        QuickLookPreview.shared.show(url)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let item = store.item(id: itemID) else { return nil }
        return actions.menu(for: item)
    }
}
