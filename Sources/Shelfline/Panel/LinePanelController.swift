import AppKit

final class LinePanelController: NSObject {
    var onAction: ((CardMenuAction) -> Void)?
    var onCommandPalette: (() -> Void)?
    var keepsVisible = false

    private let store: ShelfStore
    private let panel: KeyablePanel

    var testPanelWindow: NSWindow? { panel }
    private let stripView: CardStripView
    private var mouseMonitor: Any?
    private var keyMonitor: Any?
    private var hideTimer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var lastHover = Date()
    private var isVisible = false
    private var isCardDragging = false
    private var hoveredItemID: ShelfItem.ID?
    private var transitionID = 0
    private var currentHeight = CardMetrics.panelHeight
    private var contentHeight = CardMetrics.panelHeight
    private var isEditingCard = false
    private var isPulling = false
    private var pullStartedVisible = false
    /// 本次下拉是否已经越过垂直死区、进入“下拉展开”模式。
    private var pullExpanded = false
    private var pullBaseOffsetX: CGFloat = 0
    private var pullOffset: CGFloat = 0
    private var pullSettleTimer: Timer?
    /// 收起条中心相对屏幕中心的水平偏移，可通过抓住绳子左右拖动调整。
    private var collapsedCenterOffset: CGFloat = LinePanelController.storedCollapsedCenterOffset()
    private let collapsedHeight = RopeHandleView.collapsedHeight
    private let collapsedWidth: CGFloat = 60
    private let undoToast = NSTextField(labelWithString: "")
    private var undoToastTimer: Timer?

    init(store: ShelfStore) {
        self.store = store
        panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: CardMetrics.panelHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        stripView = CardStripView(store: store)
        super.init()

        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.contentView = stripView
        stripView.onAction = { [weak self] action in self?.onAction?(action) }
        stripView.onContentHeightRequest = { [weak self] height in
            self?.setPanelHeight(height)
        }
        stripView.onRopePullBegin = { [weak self] in self?.beginPull() }
        stripView.onRopePullChanged = { [weak self] delta in self?.updatePull(dx: delta.dx, dy: delta.dy) }
        stripView.onRopePullEnd = { [weak self] delta in self?.endPull(dx: delta.dx, dy: delta.dy) }
        configureUndoToast()

        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            self?.checkMousePosition()
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKey(event) ?? event
        }
        hideTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.checkMousePosition()
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: .shelflineCardDragDidBegin,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.isCardDragging = true
            self?.lastHover = Date()
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: .shelflineCardDragDidEnd,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.isCardDragging = false
            self?.lastHover = Date()
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: .shelflineCardReorderDidBegin,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.isCardDragging = true
            self?.lastHover = Date()
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: .shelflineCardReorderDidEnd,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.isCardDragging = false
            self?.lastHover = Date()
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: .shelflineCardHoverDidChange,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            if let value = notification.object as? String {
                self.hoveredItemID = UUID(uuidString: value)
                self.panel.makeKey()
            } else {
                self.hoveredItemID = nil
                if !self.isEditingCard { self.panel.resignKey() }
            }
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: .shelflineCardEditingDidBegin,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.isEditingCard = true
            self.lastHover = Date()
            NSApp.activate(ignoringOtherApps: true)
            self.panel.makeKey()
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: .shelflineCardEditingDidEnd,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.isEditingCard = false
            self.lastHover = Date()
            if self.hoveredItemID == nil { self.panel.resignKey() }
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: .shelflineItemDidRemove,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self, let title = notification.userInfo?["title"] as? String else { return }
            self.showUndoToast(title)
        })
    }

    deinit {
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        hideTimer?.invalidate()
        pullSettleTimer?.invalidate()
        undoToastTimer?.invalidate()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    private var screenVisibleFrame: NSRect {
        (panel.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    private static let collapsedCenterOffsetKey = "shelfline.collapsedCenterOffset"

    private static func storedCollapsedCenterOffset() -> CGFloat {
        CGFloat(UserDefaults.standard.double(forKey: collapsedCenterOffsetKey))
    }

    private func persistCollapsedCenterOffset() {
        UserDefaults.standard.set(Double(collapsedCenterOffset), forKey: Self.collapsedCenterOffsetKey)
    }

    private func collapsedFrame(in visible: NSRect) -> NSRect {
        let base = PanelGeometry.collapsedFrame(in: visible, width: collapsedWidth, height: collapsedHeight)
        let offset = PullMetrics.clampOffsetX(collapsedCenterOffset, visibleWidth: visible.width, tabWidth: collapsedWidth)
        return NSRect(x: base.origin.x + offset, y: base.origin.y, width: base.width, height: base.height)
    }

    private func expandedFrame(height: CGFloat, in visible: NSRect) -> NSRect {
        PanelGeometry.expandedFrame(height: height, in: visible)
    }

    func presentCollapsed() {
        isVisible = false
        currentHeight = collapsedHeight
        stripView.setCollapsed(true)
        stripView.setRopePulling(false)
        stripView.setRopeHandleHidden(false, animated: false)
        stripView.setContentAlphaImmediately(0)
        panel.alphaValue = 1
        panel.setFrame(collapsedFrame(in: screenVisibleFrame), display: false)
        panel.orderFrontRegardless()
    }

    func show(on screen: NSScreen? = nil) {
        let targetScreen = screen ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let targetScreen else { return }
        let visible = targetScreen.visibleFrame
        let height = max(contentHeight, collapsedHeight)
        lastHover = Date()
        transitionID += 1
        stripView.setRopeHandleHidden(true, animated: true)

        if isVisible {
            animateHeight(to: height, in: visible)
            return
        }

        isVisible = true
        currentHeight = collapsedHeight
        stripView.setCollapsed(false)
        stripView.setContentAlphaImmediately(0)
        panel.setFrame(expandedFrame(height: collapsedHeight, in: visible), display: false)
        panel.orderFrontRegardless()
        panel.alphaValue = 1

        stripView.animateContentAlpha(1, duration: 0.2)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.8, 0.3, 1)
            panel.animator().setFrame(expandedFrame(height: height, in: visible), display: true)
        }
        currentHeight = height
        panel.invalidateShadow()
    }

    func hide() {
        guard isVisible, !isCardDragging, !isEditingCard, !isPulling else { return }
        isVisible = false
        transitionID += 1
        stripView.setRopeHandleHidden(false, animated: true)
        let completedTransition = transitionID
        stripView.animateContentAlpha(0, duration: 0.12)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(expandedFrame(height: collapsedHeight, in: screenVisibleFrame), display: true)
        }, completionHandler: { [weak self] in
            guard let self, self.transitionID == completedTransition, !self.isVisible else { return }
            self.currentHeight = self.collapsedHeight
            self.stripView.setContentAlphaImmediately(0)
            self.panel.setFrame(self.collapsedFrame(in: self.screenVisibleFrame), display: false)
            self.stripView.setCollapsed(true)
            self.undoToast.alphaValue = 0
            self.undoToast.isHidden = true
        })
    }

    private func beginPull() {
        guard !isCardDragging, !isEditingCard else { return }
        pullSettleTimer?.invalidate()
        pullSettleTimer = nil
        isPulling = true
        pullStartedVisible = isVisible
        pullExpanded = pullStartedVisible
        pullBaseOffsetX = collapsedCenterOffset
        pullOffset = 0
        transitionID += 1
        lastHover = Date()
        stripView.setRopePullOffset(0)
        stripView.setRopeHandleHidden(false, animated: false)
        stripView.setRopePulling(true)
    }

    private func updatePull(dx: CGFloat, dy: CGFloat) {
        guard isPulling else { return }
        lastHover = Date()
        let visible = screenVisibleFrame
        collapsedCenterOffset = PullMetrics.clampOffsetX(
            pullBaseOffsetX + dx,
            visibleWidth: visible.width,
            tabWidth: collapsedWidth
        )

        if !pullExpanded {
            if !pullStartedVisible && dy > PullMetrics.verticalDeadzone {
                pullExpanded = true
                isVisible = true
                currentHeight = collapsedHeight
                stripView.setCollapsed(false)
                stripView.setContentAlphaImmediately(0)
                panel.orderFrontRegardless()
                panel.alphaValue = 1
            } else {
                // 还在水平拖动阶段：收起条跟随手指左右移动。
                panel.setFrame(collapsedFrame(in: visible), display: true)
                return
            }
        }

        let targetHeight = max(contentHeight, collapsedHeight)
        pullOffset = PullMetrics.handleOffset(
            contentHeight: targetHeight,
            collapsedHeight: collapsedHeight,
            distance: dy
        )
        let height = PullMetrics.panelHeight(
            collapsedHeight: collapsedHeight,
            contentHeight: targetHeight,
            distance: dy
        )
        currentHeight = height
        panel.setFrame(expandedFrame(height: height, in: visible), display: true)
        stripView.setRopePullOffset(pullOffset)
        stripView.setContentAlphaImmediately(PullMetrics.revealAlpha(for: dy))
    }

    private func endPull(dx: CGFloat, dy: CGFloat) {
        guard isPulling else { return }
        isPulling = false
        lastHover = Date()

        if PullMetrics.isTap(dx: dx, dy: dy) {
            stripView.setRopePulling(false)
            if pullStartedVisible {
                hide()
            } else {
                resetToCollapsedAfterClick()
                show()
            }
            return
        }
        persistCollapsedCenterOffset()
        if !pullExpanded && dy <= PullMetrics.verticalDeadzone {
            // 纯水平拖动（或几乎没动）：直接落到新的收起位置，不做展开动画。
            stripView.setRopePulling(false)
            if pullStartedVisible {
                hide()
            } else {
                isVisible = false
                currentHeight = collapsedHeight
                pullOffset = 0
                stripView.setContentAlphaImmediately(0)
                stripView.setCollapsed(true)
                panel.setFrame(collapsedFrame(in: screenVisibleFrame), display: true)
            }
            return
        }
        settlePull(expand: PullMetrics.shouldExpand(dy))
    }

    /// 轻点展开时窗口已经被撑成全宽，先无动画回到收起态，再走正常的展开动画。
    private func resetToCollapsedAfterClick() {
        isVisible = false
        currentHeight = collapsedHeight
        pullOffset = 0
        stripView.setContentAlphaImmediately(0)
        stripView.setCollapsed(true)
        panel.setFrame(collapsedFrame(in: screenVisibleFrame), display: false)
    }

    private func settlePull(expand: Bool) {
        pullSettleTimer?.invalidate()
        let fromHeight = currentHeight
        let fromOffset = pullOffset
        let targetHeight = expand ? max(contentHeight, collapsedHeight) : collapsedHeight
        let duration = expand ? 0.22 : 0.18
        if expand {
            stripView.animateContentAlpha(1, duration: duration)
            stripView.fadeRopeHandleOut(duration: 0.16)
        } else {
            stripView.animateContentAlpha(0, duration: 0.12)
        }

        let start = Date()
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            let t = min(1, CGFloat(Date().timeIntervalSince(start) / duration))
            let eased = 1 - pow(1 - t, 3)
            let height = fromHeight + (targetHeight - fromHeight) * eased
            let offset = fromOffset * (1 - eased)
            self.currentHeight = height
            self.pullOffset = offset
            self.panel.setFrame(self.expandedFrame(height: height, in: self.screenVisibleFrame), display: true)
            self.stripView.setRopePullOffset(offset)
            if t >= 1 {
                timer.invalidate()
                self.pullSettleTimer = nil
                self.finishPullSettle(expand: expand)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        pullSettleTimer = timer
    }

    private func finishPullSettle(expand: Bool) {
        stripView.setRopePulling(false)
        if expand {
            isVisible = true
            currentHeight = max(contentHeight, collapsedHeight)
            stripView.setCollapsed(false)
            stripView.setContentAlphaImmediately(1)
            stripView.setRopeHandleHidden(true, animated: false)
            panel.setFrame(expandedFrame(height: currentHeight, in: screenVisibleFrame), display: false)
            lastHover = Date()
        } else {
            isVisible = false
            currentHeight = collapsedHeight
            stripView.setContentAlphaImmediately(0)
            stripView.setCollapsed(true)
            stripView.setRopeHandleHidden(false, animated: false)
            panel.setFrame(collapsedFrame(in: screenVisibleFrame), display: false)
            undoToast.alphaValue = 0
            undoToast.isHidden = true
        }
    }

    private func setPanelHeight(_ height: CGFloat) {
        guard abs(height - contentHeight) > 0.5 else { return }
        contentHeight = height
        guard isVisible, !isPulling, pullSettleTimer == nil else { return }
        animateHeight(to: height)
    }

    private func animateHeight(to height: CGFloat, duration: TimeInterval = 0.15, in visible: NSRect? = nil) {
        currentHeight = height
        guard isVisible, !isPulling else { return }
        let target = expandedFrame(height: height, in: visible ?? screenVisibleFrame)
        var frame = panel.frame
        if abs(frame.width - target.width) > 0.5 || abs(frame.minX - target.minX) > 0.5 {
            frame.origin.x = target.minX
            frame.size.width = target.width
            panel.setFrame(frame, display: false)
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(target, display: true)
        }
        panel.invalidateShadow()
    }

    func toggle() {
        isVisible ? hide() : show()
    }

    func beginEditing(itemID: ShelfItem.ID) {
        stripView.beginEditing(itemID: itemID)
    }

    func beginAddingTodo(itemID: ShelfItem.ID) {
        stripView.beginAddingTodo(itemID: itemID)
    }

    func beginFilter() {
        stripView.beginFilter()
    }

    func revealItem(id: ShelfItem.ID) {
        store.revealStackItem(id: id)
        show()
        DispatchQueue.main.async { [weak self] in
            self?.stripView.revealItem(id: id)
        }
    }

    func savePreview(to url: URL) {
        guard let view = panel.contentView else { return }
        let rect = view.bounds
        guard let representation = view.bitmapImageRepForCachingDisplay(in: rect) else { return }
        view.cacheDisplay(in: rect, to: representation)
        guard let data = representation.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: url)
    }

    private func configureUndoToast() {
        undoToast.font = .systemFont(ofSize: 11, weight: .medium)
        undoToast.textColor = .labelColor
        undoToast.alignment = .center
        undoToast.wantsLayer = true
        undoToast.layer?.cornerRadius = 8
        undoToast.layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.94).cgColor
        undoToast.layer?.borderWidth = 1
        undoToast.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.55).cgColor
        undoToast.alphaValue = 0
        undoToast.isHidden = true
        undoToast.autoresizingMask = [.maxYMargin, .minXMargin, .maxXMargin]
        stripView.addSubview(undoToast)
    }

    private func showUndoToast(_ title: String) {
        guard isVisible else { return }
        undoToastTimer?.invalidate()
        undoToast.stringValue = "已取下「\(title)」 · ⌘Z 撤销"
        let maxWidth = max(stripView.bounds.width - 64, 120)
        let width = min(undoToast.intrinsicContentSize.width + 24, maxWidth)
        undoToast.frame = NSRect(
            x: (stripView.bounds.width - width) / 2,
            y: 12,
            width: width,
            height: 24
        )
        undoToast.isHidden = false
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            undoToast.animator().alphaValue = 1
        }
        undoToastTimer = Timer.scheduledTimer(withTimeInterval: 1.8, repeats: false) { [weak self] _ in
            guard let self else { return }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.28
                self.undoToast.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                self?.undoToast.isHidden = true
            })
        }
    }

    private var isTypingInTextField: Bool {
        guard let responder = panel.firstResponder else { return false }
        return responder is NSTextView || responder is NSTextField
    }

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        guard isVisible, panel.isKeyWindow, !isEditingCard else { return event }
        if event.modifierFlags.contains(.command), event.keyCode == 3 {
            stripView.toggleFilter()
            panel.makeKey()
            return nil
        }
        if event.modifierFlags.contains(.command), event.keyCode == 40 {
            onCommandPalette?()
            return nil
        }
        guard !isTypingInTextField else { return event }
        switch event.keyCode {
        case 123, 124:
            guard stripView.selectNextCard(forward: event.keyCode == 124) else { return event }
            panel.makeKey()
        case 36:
            guard let item = stripView.selectedCard else { return event }
            activate(item)
        case 49:
            if let item = stripView.selectedCard, item.kind == .todo {
                toggleFirstTodo(of: item)
            } else if let id = stripView.selectedCard?.id ?? hoveredItemID,
                      let item = store.item(id: id),
                      item.kind != .link,
                      let url = item.url {
                QuickLookPreview.shared.show(url)
            } else {
                return event
            }
        case 51:
            guard let id = stripView.selectedCard?.id ?? hoveredItemID else { return event }
            store.remove(id: id)
        case 6 where event.modifierFlags.contains(.command):
            if event.modifierFlags.contains(.shift) {
                store.redo()
            } else {
                store.undo()
            }
        case 53:
            if stripView.isFilteringCards {
                stripView.endFilter()
            } else {
                hide()
            }
        default:
            return event
        }
        return nil
    }

    private func activate(_ item: ShelfItem) {
        switch item.kind {
        case .note:
            beginEditing(itemID: item.id)
        case .todo:
            beginAddingTodo(itemID: item.id)
        case .recentFiles:
            onAction?(.openRecentFiles)
        default:
            if let url = item.url { NSWorkspace.shared.open(url) }
        }
    }

    private func toggleFirstTodo(of item: ShelfItem) {
        guard var todos = item.todos, !todos.isEmpty else { return }
        let index = todos.firstIndex { !$0.isCompleted } ?? todos.count - 1
        todos[index].isCompleted.toggle()
        store.updateTodos(id: item.id, todos: todos)
    }

    private func checkMousePosition() {
        let mouse = NSEvent.mouseLocation
        if isEditingCard {
            lastHover = Date()
            return
        }
        if isCardDragging {
            lastHover = Date()
            stripView.autoScrollIfNeeded(screenPoint: mouse)
            return
        }
        if isPulling {
            lastHover = Date()
            return
        }
        if isVisible {
            let topEdge = panel.frame.maxY >= mouse.y && mouse.y >= panel.frame.maxY - 5
            let isPointerInside = panel.frame.contains(mouse) || topEdge
            if keepsVisible || isPointerInside { lastHover = Date() }
            if PanelVisibilityPolicy.shouldHide(
                isVisible: isVisible,
                keepsVisible: keepsVisible,
                isDragging: isCardDragging,
                isPointerInside: isPointerInside,
                elapsed: Date().timeIntervalSince(lastHover)
            ) {
                hide()
            }
        }
    }
}
