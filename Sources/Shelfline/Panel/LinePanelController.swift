import AppKit

final class LinePanelController: NSObject {
    var onAction: ((CardMenuAction) -> Void)?
    var isAutomaticRevealPaused = false
    var keepsVisible = false

    private let store: ShelfStore
    private let panel: KeyablePanel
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
    private let panelHeight: CGFloat = 220

    init(store: ShelfStore) {
        self.store = store
        panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 220),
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
                self.panel.resignKey()
            }
        })
    }

    deinit {
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        hideTimer?.invalidate()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    func show(on screen: NSScreen? = nil) {
        let targetScreen = screen ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let targetScreen else { return }
        let visible = targetScreen.visibleFrame
        let target = NSRect(x: visible.minX, y: visible.maxY - panelHeight, width: visible.width, height: panelHeight)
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
        guard isVisible, !isCardDragging else { return }
        isVisible = false
        transitionID += 1
        let completedTransition = transitionID
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(panel.frame.offsetBy(dx: 0, dy: panelHeight - 8), display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, self.transitionID == completedTransition, !self.isVisible else { return }
            self.panel.orderOut(nil)
        })
    }

    func toggle() {
        isVisible ? hide() : show()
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

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        guard isVisible, panel.isKeyWindow else { return event }
        switch event.keyCode {
        case 49:
            guard let id = hoveredItemID, let url = store.item(id: id)?.url else { return event }
            QuickLookPreview.shared.show(url)
        case 51:
            guard let id = hoveredItemID else { return event }
            store.remove(id: id)
        case 6 where event.modifierFlags.contains(.command):
            store.undoLastRemoval()
        case 53:
            hide()
        default:
            return event
        }
        return nil
    }

    private func checkMousePosition() {
        let mouse = NSEvent.mouseLocation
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
