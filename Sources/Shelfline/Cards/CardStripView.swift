import AppKit

final class CardStripView: NSView, NSSearchFieldDelegate {
    var onAction: ((CardMenuAction) -> Void)?
    var onContentHeightRequest: ((CGFloat) -> Void)?

    private let scrollView = NSScrollView()
    private let container: CardContainerView
    private let dropZone: RemoveDropZoneView
    private let newCardButton = NSButton()
    private let searchField = NSSearchField()
    private var isFiltering = false
    private var observers: [NSObjectProtocol] = []

    var isFilteringCards: Bool { isFiltering }
    var selectedCard: ShelfItem? { container.selectedItem }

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

        searchField.frame = NSRect(x: 16, y: bounds.height - 32, width: 280, height: 24)
        searchField.placeholderString = "筛选卡片：标题、标签、待办…"
        searchField.font = DesignTokens.Typography.cardMeta
        searchField.delegate = self
        searchField.isHidden = true
        searchField.sendsWholeSearchString = false
        addSubview(searchField)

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

    // MARK: - Filter

    func beginFilter() {
        guard !isFiltering else {
            window?.makeFirstResponder(searchField)
            searchField.selectText(nil)
            return
        }
        isFiltering = true
        searchField.isHidden = false
        window?.makeFirstResponder(searchField)
        searchField.selectText(nil)
    }

    func endFilter(reset: Bool = true) {
        guard isFiltering else { return }
        isFiltering = false
        searchField.isHidden = true
        if reset {
            searchField.stringValue = ""
            container.filter = CardFilter()
        }
        container.selectItem(id: nil)
        window?.makeFirstResponder(nil)
    }

    func toggleFilter() {
        isFiltering ? endFilter() : beginFilter()
    }

    @discardableResult
    func selectNextCard(forward: Bool) -> Bool {
        container.selectNext(forward: forward)
    }

    func clearCardSelection() {
        container.selectItem(id: nil)
    }

    func controlTextDidChange(_ obj: Notification) {
        container.filter = CardFilter(text: searchField.stringValue)
        if !searchField.stringValue.isEmpty {
            container.selectNext(forward: true)
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.cancelOperation(_:)):
            if !searchField.stringValue.isEmpty {
                searchField.stringValue = ""
                container.filter = CardFilter()
            } else {
                endFilter()
            }
            return true
        case #selector(NSResponder.insertNewline(_:)):
            container.selectNext(forward: true)
            return true
        case #selector(NSResponder.moveDown(_:)):
            container.selectNext(forward: true)
            return true
        case #selector(NSResponder.moveUp(_:)):
            container.selectNext(forward: false)
            return true
        default:
            return false
        }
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
        searchField.frame = NSRect(x: 16, y: bounds.height - 32, width: 280, height: 24)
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
