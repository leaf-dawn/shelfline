import AppKit

final class LinePanelController: NSObject {
    var onAction: ((CardMenuAction) -> Void)?
    var onCommandPalette: (() -> Void)?
    var isAutomaticRevealPaused = false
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
    private var pullBaseHeight: CGFloat = 0
    private var pullTranslation: CGFloat = 0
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
        stripView.onRopePull = { [weak self] translation in self?.updatePull(translation) }
        stripView.onRopePullEnd = { [weak self] in self?.endPull() }
        stripView.onRopeDoubleClick = { [weak self] in self?.toggle() }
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
        undoToastTimer?.invalidate()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    private var screenVisibleFrame: NSRect {
        (panel.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    private func collapsedFrame(in visible: NSRect) -> NSRect {
        PanelGeometry.collapsedFrame(in: visible, width: collapsedWidth, height: collapsedHeight)
    }

    private func expandedFrame(height: CGFloat, in visible: NSRect) -> NSRect {
        PanelGeometry.expandedFrame(height: height, in: visible)
    }

    func presentCollapsed() {
        isVisible = false
        currentHeight = collapsedHeight
        stripView.setCollapsed(true)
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
        isPulling = true
        transitionID += 1
        lastHover = Date()
        pullTranslation = 0
        pullBaseHeight = isVisible ? currentHeight : collapsedHeight
        if !isVisible {
            isVisible = true
            currentHeight = collapsedHeight
            stripView.setCollapsed(false)
            stripView.setContentAlphaImmediately(0)
            panel.setFrame(expandedFrame(height: collapsedHeight, in: screenVisibleFrame), display: false)
            panel.orderFrontRegardless()
        }
    }

    private func updatePull(_ translation: CGFloat) {
        guard isPulling else { return }
        lastHover = Date()
        pullTranslation = translation
        let height = RopeHandleView.pulledHeight(
            base: pullBaseHeight,
            translation: translation,
            minimum: collapsedHeight,
            maximum: max(contentHeight, collapsedHeight)
        )
        if height > collapsedHeight + 6 { stripView.setCollapsed(false) }
        let reveal = min(1, max(0, (height - collapsedHeight) / 84))
        stripView.setContentAlphaImmediately(reveal)
        guard abs(height - currentHeight) > 0.2 else { return }
        currentHeight = height
        panel.setFrame(expandedFrame(height: height, in: screenVisibleFrame), display: true)
        panel.invalidateShadow()
    }

    private func endPull() {
        guard isPulling else { return }
        isPulling = false
        lastHover = Date()
        guard !RopeHandleView.shouldCollapse(
            height: currentHeight,
            translation: pullTranslation,
            minimum: collapsedHeight
        ) else {
            hide()
            return
        }
        isVisible = true
        stripView.setCollapsed(false)
        stripView.animateContentAlpha(1, duration: 0.12)
        animateHeight(to: max(contentHeight, collapsedHeight), duration: 0.18)
    }

    private func setPanelHeight(_ height: CGFloat) {
        guard abs(height - contentHeight) > 0.5 else { return }
        contentHeight = height
        guard isVisible, !isPulling else { return }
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
            return
        }

        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }),
              PanelVisibilityPolicy.shouldReveal(
                isVisible: isVisible,
                isPaused: isAutomaticRevealPaused,
                isPointerAtTopEdge: mouse.y >= screen.frame.maxY - 3
              ) else { return }
        show(on: screen)
    }
}
