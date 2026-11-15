import AppKit

final class CardStripView: NSView {
    var onAction: ((CardMenuAction) -> Void)?
    var onContentHeightRequest: ((CGFloat) -> Void)?

    private let scrollView = NSScrollView()
    private let container: CardContainerView
    private let dropZone: RemoveDropZoneView
    private let newCardButton = NSButton()
    private var observers: [NSObjectProtocol] = []

    init(store: ShelfStore) {
        container = CardContainerView(store: store)
        dropZone = RemoveDropZoneView(store: store)
        super.init(frame: NSRect(x: 0, y: 0, width: 900, height: 220))
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        scrollView.frame = bounds
        scrollView.autoresizingMask = [.width, .height]
        scrollView.drawsBackground = false
        scrollView.contentView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = container
        addSubview(scrollView)

        dropZone.frame = NSRect(x: bounds.width - 156, y: bounds.height - 178, width: 132, height: 132)
        dropZone.isHidden = true
        addSubview(dropZone)

        newCardButton.frame = NSRect(x: bounds.width - 76, y: bounds.height - 152, width: 52, height: 52)
        newCardButton.title = "+"
        newCardButton.font = .systemFont(ofSize: 25, weight: .light)
        newCardButton.bezelStyle = .circular
        newCardButton.wantsLayer = true
        newCardButton.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.24).cgColor
        newCardButton.layer?.borderColor = NSColor.white.withAlphaComponent(0.5).cgColor
        newCardButton.layer?.borderWidth = 1
        newCardButton.toolTip = "新建卡片"
        newCardButton.target = container
        newCardButton.action = #selector(CardContainerView.showNewCardMenu(_:))
        addSubview(newCardButton)

        container.onAction = { [weak self] action in self?.onAction?(action) }
        container.onRequestPanelHeight = { [weak self] height in
            self?.onContentHeightRequest?(height)
        }
        store.didChange = { [weak self] in
            DispatchQueue.main.async { self?.container.reloadCards() }
        }
        container.reloadCards()
        observers.append(NotificationCenter.default.addObserver(
            forName: .shelflineCardDragDidBegin,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.dropZone.isHidden = false
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: .shelflineCardDragDidEnd,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.dropZone.isHidden = true
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: .shelflineAppearanceDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.container.reloadCards()
            self?.container.needsDisplay = true
        })
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func revealItem(id: ShelfItem.ID) {
        container.revealItem(id: id)
    }

    func beginEditing(itemID: ShelfItem.ID) {
        container.beginEditing(itemID: itemID)
    }

    func beginAddingTodo(itemID: ShelfItem.ID) {
        container.beginAddingTodo(itemID: itemID)
    }

    func autoScrollIfNeeded(screenPoint: NSPoint) {
        guard let window else { return }
        let windowPoint = window.convertFromScreen(NSRect(origin: screenPoint, size: .zero)).origin
        let point = convert(windowPoint, from: nil)
        if !dropZone.isHidden, dropZone.bounds.contains(dropZone.convert(point, from: self)) { return }

        let threshold: CGFloat = 76
        let delta: CGFloat
        if point.x < threshold {
            delta = -18
        } else if point.x > bounds.width - threshold {
            delta = 18
        } else {
            return
        }

        let clip = scrollView.contentView
        let maximum = max(0, container.frame.width - clip.bounds.width)
        guard maximum > 0 else { return }
        var origin = clip.bounds.origin
        origin.x = min(maximum, max(0, origin.x + delta))
        clip.setBoundsOrigin(origin)
    }

    override func layout() {
        super.layout()
        scrollView.frame = bounds
        container.updateViewport()
        dropZone.frame = NSRect(x: bounds.width - 156, y: bounds.height - 178, width: 132, height: 132)
        newCardButton.frame = NSRect(x: bounds.width - 76, y: bounds.height - 152, width: 52, height: 52)
    }

    override func draw(_ dirtyRect: NSRect) {
        let gradient = NSGradient(colors: [
            NSColor.black.withAlphaComponent(0.18),
            NSColor.black.withAlphaComponent(0.05),
            NSColor.clear
        ])
        gradient?.draw(in: bounds, angle: -90)
    }
}
