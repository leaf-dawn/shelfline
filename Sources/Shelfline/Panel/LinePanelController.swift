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
    private var isEditingCard = false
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

    func show(on screen: NSScreen? = nil) {
        let targetScreen = screen ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let targetScreen else { return }
        let visible = targetScreen.visibleFrame
        let target = NSRect(x: visible.minX, y: visible.maxY - currentHeight, width: visible.width, height: currentHeight)
        lastHover = Date()
        transitionID += 1

        if isVisible {
            panel.animator().setFrame(target, display: true)
            return
        }
        isVisible = true
        panel.setFrame(NSRect(x: target.minX, y: target.maxY - 10, width: target.width, height: target.height), display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.32
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.85, 0.25, 1)
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = 1
        }
    }

    func hide() {
        guard isVisible, !isCardDragging, !isEditingCard else { return }
        isVisible = false
        transitionID += 1
        let completedTransition = transitionID
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(panel.frame.offsetBy(dx: 0, dy: currentHeight - 8), display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, self.transitionID == completedTransition, !self.isVisible else { return }
            self.panel.orderOut(nil)
        })
    }

    private func setPanelHeight(_ height: CGFloat) {
        guard abs(height - currentHeight) > 0.5 else { return }
        currentHeight = height
        guard isVisible else { return }
        let top = panel.frame.maxY
        let target = NSRect(x: panel.frame.minX, y: top - height, width: panel.frame.width, height: height)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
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
