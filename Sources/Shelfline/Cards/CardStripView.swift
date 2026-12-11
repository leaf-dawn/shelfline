import AppKit

final class CardStripView: NSView, NSSearchFieldDelegate {
    var onAction: ((CardMenuAction) -> Void)?
    var onContentHeightRequest: ((CGFloat) -> Void)?
    var onRopePullBegin: (() -> Void)?
    var onRopePullChanged: ((CGFloat) -> Void)?
    var onRopePullEnd: ((CGFloat) -> Void)?

    private let backdrop = StripBackdropView()
    private let scrollView = NSScrollView()
    private let container: CardContainerView
    private let dropZone: RemoveDropZoneView
    private let ropeHandle = RopeHandleView()
    private let newCardButton = NSButton()
    private let searchField = NSSearchField()
    private let chipDefinitions: [(title: String, kinds: Set<ShelfItemKind>)] = [
        ("全部", []),
        ("便签", [.note]),
        ("待办", [.todo]),
        ("文件", [.file, .folder, .image]),
        ("应用", [.application]),
        ("链接", [.link])
    ]
    private var chips: [NSButton] = []
    private var activeChipIndex = 0
    private var isFiltering = false
    private var isCollapsed = false
    private var observers: [NSObjectProtocol] = []
    private let overflowBadge = NSButton()
    private let fadeMask = CAGradientLayer()
    private var isFadeMaskAttached = false

    var isFilteringCards: Bool { isFiltering }
    var selectedCard: ShelfItem? { container.selectedItem }
    var isCollapsedState: Bool { isCollapsed }
    var ropeFrame: NSRect { ropeHandle.frame }
    private(set) var isRopePulling = false

    init(store: ShelfStore) {
        container = CardContainerView(store: store)
        dropZone = RemoveDropZoneView(store: store)
        super.init(frame: NSRect(x: 0, y: 0, width: 900, height: 220))
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        backdrop.frame = bounds
        backdrop.autoresizingMask = [.width, .height]
        addSubview(backdrop)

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
        scrollView.contentView.postsBoundsChangedNotifications = true
        container.wantsLayer = true
        fadeMask.startPoint = CGPoint(x: 0, y: 0.5)
        fadeMask.endPoint = CGPoint(x: 1, y: 0.5)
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

        configureChips()
        configureRopeHandle()
        configureOverflowBadge()

        container.onAction = { [weak self] action in self?.onAction?(action) }
        container.onRequestPanelHeight = { [weak self] height in
            self?.onContentHeightRequest?(height)
        }
        container.onLayoutChanged = { [weak self] in self?.updateOverflowUI() }
        store.didChange = { [weak self] in
            DispatchQueue.main.async { self?.container.reloadCards() }
        }
        container.reloadCards()
        observers.append(NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: scrollView.contentView,
            queue: .main
        ) { [weak self] _ in
            self?.updateOverflowUI()
        })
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

    // MARK: - Collapsed rope

    func setCollapsed(_ collapsed: Bool) {
        guard collapsed != isCollapsed else { return }
        isCollapsed = collapsed
        scrollView.isHidden = collapsed
        newCardButton.isHidden = collapsed
        dropZone.isHidden = true
        searchField.isHidden = collapsed || !isFiltering
        chips.forEach { $0.isHidden = collapsed || isFiltering }
        needsLayout = true
        updateOverflowUI()
    }

    /// 拖动期间把手柄视图撑满整个面板，好让绳子和抓手跟着鼠标往下走。
    func setRopePulling(_ pulling: Bool) {
        guard pulling != isRopePulling else { return }
        isRopePulling = pulling
        ropeHandle.pullOffset = 0
        needsLayout = true
    }

    func setRopePullOffset(_ offset: CGFloat) {
        ropeHandle.pullOffset = offset
    }

    func fadeRopeHandleOut(duration: TimeInterval) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            ropeHandle.animator().alphaValue = 0
        }
    }

    /// 面板展开时收起绳子；重新收起时再取出来。
    func setRopeHandleHidden(_ hidden: Bool, animated: Bool) {
        if hidden {
            guard animated else {
                ropeHandle.alphaValue = 0
                ropeHandle.isHidden = true
                return
            }
            guard !ropeHandle.isHidden, ropeHandle.alphaValue > 0 else {
                ropeHandle.isHidden = true
                return
            }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.12
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                ropeHandle.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                guard let self, !self.isRopePulling else { return }
                self.ropeHandle.isHidden = true
            })
        } else {
            ropeHandle.isHidden = false
            guard animated else {
                ropeHandle.alphaValue = 1
                return
            }
            ropeHandle.alphaValue = 0
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.14
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                ropeHandle.animator().alphaValue = 1
            }
        }
    }

    // MARK: - Content visibility

    private(set) var contentAlpha: CGFloat = 1

    func setContentAlphaImmediately(_ alpha: CGFloat) {
        contentAlpha = alpha
        backdrop.alphaValue = alpha
        scrollView.alphaValue = alpha
        newCardButton.alphaValue = alpha
        searchField.alphaValue = alpha
        overflowBadge.alphaValue = alpha
        chips.forEach { $0.alphaValue = alpha }
    }

    func animateContentAlpha(_ alpha: CGFloat, duration: TimeInterval) {
        contentAlpha = alpha
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            backdrop.animator().alphaValue = alpha
            scrollView.animator().alphaValue = alpha
            newCardButton.animator().alphaValue = alpha
            searchField.animator().alphaValue = alpha
            overflowBadge.animator().alphaValue = alpha
            for chip in chips { chip.animator().alphaValue = alpha }
        }
    }

    private func configureRopeHandle() {
        ropeHandle.autoresizingMask = [.minXMargin, .maxXMargin, .minYMargin]
        ropeHandle.toolTip = "按住下拉展开 · 轻点切换"
        ropeHandle.onPullBegin = { [weak self] in self?.onRopePullBegin?() }
        ropeHandle.onPullChanged = { [weak self] distance in self?.onRopePullChanged?(distance) }
        ropeHandle.onPullEnd = { [weak self] distance in self?.onRopePullEnd?(distance) }
        addSubview(ropeHandle)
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
        chips.forEach { $0.isHidden = true }
        window?.makeFirstResponder(searchField)
        searchField.selectText(nil)
    }

    func endFilter(reset: Bool = true) {
        guard isFiltering else { return }
        isFiltering = false
        searchField.isHidden = true
        chips.forEach { $0.isHidden = isCollapsed }
        if reset {
            searchField.stringValue = ""
            container.filter = CardFilter()
            activeChipIndex = 0
            updateChipAppearance()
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
        container.filter = CardFilter(text: searchField.stringValue, kinds: container.filter.kinds)
        if !searchField.stringValue.isEmpty {
            container.selectNext(forward: true)
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.cancelOperation(_:)):
            if !searchField.stringValue.isEmpty {
                searchField.stringValue = ""
                container.filter = CardFilter(text: "", kinds: container.filter.kinds)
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

    // MARK: - Overflow affordance

    private func configureOverflowBadge() {
        overflowBadge.isBordered = false
        overflowBadge.wantsLayer = true
        overflowBadge.layer?.cornerRadius = 12
        overflowBadge.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.12).cgColor
        overflowBadge.layer?.borderWidth = 1
        overflowBadge.layer?.borderColor = NSColor.white.withAlphaComponent(0.2).cgColor
        overflowBadge.isHidden = true
        overflowBadge.toolTip = "滚动查看后面的卡片"
        overflowBadge.target = self
        overflowBadge.action = #selector(scrollToMoreCards)
        addSubview(overflowBadge)
    }

    private var currentOverflowState: CardOverflowState.Result {
        CardOverflowState.evaluate(
            frames: container.visibleCardFrames,
            visible: scrollView.contentView.bounds
        )
    }

    private func updateOverflowUI() {
        guard !isCollapsed else {
            overflowBadge.isHidden = true
            removeFadeMask()
            return
        }
        let state = currentOverflowState
        updateOverflowBadge(for: state)
        updateEdgeFade(for: state, visible: scrollView.contentView.bounds)
    }

    private func updateOverflowBadge(for state: CardOverflowState.Result) {
        let title: String?
        if state.hiddenRight > 0 {
            title = "还有 \(state.hiddenRight) 张 →"
        } else if state.hasMoreRight {
            title = "向右 →"
        } else if state.hasMoreLeft {
            title = "← 回到开头"
        } else {
            title = nil
        }
        guard let title else {
            overflowBadge.isHidden = true
            return
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: DesignTokens.Typography.cardMeta,
            .foregroundColor: NSColor.white.withAlphaComponent(0.85)
        ]
        overflowBadge.attributedTitle = NSAttributedString(string: title, attributes: attributes)
        let width = ceil((title as NSString).size(withAttributes: attributes).width) + 24
        overflowBadge.frame = NSRect(
            x: max(16, bounds.width - 16 - width),
            y: bounds.height - 32,
            width: width,
            height: 24
        )
        overflowBadge.isHidden = false
        overflowBadge.alphaValue = contentAlpha
    }

    private func updateEdgeFade(for state: CardOverflowState.Result, visible: NSRect) {
        guard state.isOverflowing, let layer = container.layer else {
            removeFadeMask()
            return
        }
        let width = max(container.bounds.width, 1)
        let fadeWidth: CGFloat = 56
        let fadeStart = min(1, max(0, (visible.minX + fadeWidth) / width))
        let fadeEnd = min(1, max(fadeStart, (visible.maxX - fadeWidth) / width))
        let clear = NSColor.clear.cgColor
        let solid = NSColor.black.cgColor

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fadeMask.frame = container.bounds
        fadeMask.colors = [
            state.hasMoreLeft ? clear : solid,
            solid,
            solid,
            state.hasMoreRight ? clear : solid
        ]
        fadeMask.locations = [
            0,
            NSNumber(value: Double(fadeStart)),
            NSNumber(value: Double(fadeEnd)),
            1
        ]
        CATransaction.commit()

        if !isFadeMaskAttached {
            layer.mask = fadeMask
            isFadeMaskAttached = true
        }
    }

    private func removeFadeMask() {
        guard isFadeMaskAttached else { return }
        container.layer?.mask = nil
        isFadeMaskAttached = false
    }

    @objc private func scrollToMoreCards() {
        let clip = scrollView.contentView
        let maximum = max(0, container.frame.width - clip.bounds.width)
        guard maximum > 0 else { return }
        let state = currentOverflowState
        let target: CGFloat
        if state.hasMoreRight {
            target = min(maximum, clip.bounds.origin.x + clip.bounds.width * 0.8)
        } else {
            target = 0
        }
        guard abs(target - clip.bounds.origin.x) > 0.5 else { return }
        let origin = NSPoint(x: target, y: clip.bounds.origin.y)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            clip.animator().setBoundsOrigin(origin)
        } completionHandler: { [weak self] in
            guard let self else { return }
            self.scrollView.reflectScrolledClipView(clip)
            self.updateOverflowUI()
        }
    }

    // MARK: - Filter chips

    var filterChipTitles: [String] { chipDefinitions.map(\.title) }
    var activeFilter: CardFilter { container.filter }
    var isShowingChips: Bool { chips.contains { !$0.isHidden } }

    func selectFilterChip(at index: Int) {
        guard chips.indices.contains(index) else { return }
        chipClicked(chips[index])
    }

    private func configureChips() {
        for (index, definition) in chipDefinitions.enumerated() {
            let button = NSButton(title: definition.title, target: self, action: #selector(chipClicked(_:)))
            button.tag = index
            button.isBordered = false
            button.wantsLayer = true
            button.layer?.cornerRadius = 11
            button.layer?.borderWidth = 1
            button.font = DesignTokens.Typography.cardMeta
            button.toolTip = index == 0 ? "显示全部卡片" : "只看\(definition.title)卡片"
            chips.append(button)
            addSubview(button)
        }
        updateChipAppearance()
    }

    @objc private func chipClicked(_ sender: NSButton) {
        guard chipDefinitions.indices.contains(sender.tag) else { return }
        activeChipIndex = sender.tag
        let kinds = chipDefinitions[sender.tag].kinds
        container.filter = CardFilter(text: searchField.stringValue, kinds: kinds)
        container.selectItem(id: nil)
        updateChipAppearance()
    }

    private func updateChipAppearance() {
        for (index, button) in chips.enumerated() {
            let selected = index == activeChipIndex
            button.layer?.backgroundColor = selected
                ? NSColor.white.withAlphaComponent(0.26).cgColor
                : NSColor.white.withAlphaComponent(0.08).cgColor
            button.layer?.borderColor = selected
                ? NSColor.white.withAlphaComponent(0.42).cgColor
                : NSColor.white.withAlphaComponent(0.14).cgColor
            button.attributedTitle = NSAttributedString(
                string: chipDefinitions[index].title,
                attributes: [
                    .font: DesignTokens.Typography.cardMeta,
                    .foregroundColor: selected
                        ? NSColor.white
                        : NSColor.white.withAlphaComponent(0.62)
                ]
            )
        }
    }

    private func layoutChips() {
        let y = bounds.height - 32
        var x: CGFloat = 16
        for button in chips {
            let text = (button.attributedTitle.string as NSString)
            let width = ceil(text.size(withAttributes: [.font: DesignTokens.Typography.cardMeta]).width) + 22
            button.frame = NSRect(x: x, y: y, width: width, height: 24)
            x += width + DesignTokens.Spacing.chipGap + 2
        }
    }

    override func layout() {
        super.layout()
        backdrop.frame = bounds
        scrollView.frame = bounds
        container.updateViewport()
        dropZone.frame = NSRect(x: bounds.width - 156, y: bounds.height - 178, width: 132, height: 132)
        newCardButton.frame = NSRect(x: bounds.width - 76, y: bounds.height - 152, width: 52, height: 52)
        searchField.frame = NSRect(x: 16, y: bounds.height - 32, width: 280, height: 24)
        ropeHandle.frame = isRopePulling
            ? NSRect(x: (bounds.width - RopeHandleView.width) / 2, y: 0, width: RopeHandleView.width, height: bounds.height)
            : NSRect(
                x: (bounds.width - RopeHandleView.width) / 2,
                y: bounds.height - RopeHandleView.height,
                width: RopeHandleView.width,
                height: RopeHandleView.height
            )
        layoutChips()
        updateOverflowUI()
    }
}

private final class StripBackdropView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let gradient = NSGradient(colors: [
            NSColor.black.withAlphaComponent(0.18),
            NSColor.black.withAlphaComponent(0.05),
            NSColor.clear
        ])
        gradient?.draw(in: bounds, angle: -90)
    }
}
