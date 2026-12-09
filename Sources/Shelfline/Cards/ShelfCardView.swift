import AppKit
import ImageIO
import QuickLookThumbnailing

final class ShelfCardView: NSView, NSDraggingSource {
    var shelfItemID: ShelfItem.ID { itemID }

    private let itemID: ShelfItem.ID
    private let store: ShelfStore
    private let actions: ShelfCardActionController
    private let imageView = NSImageView()
    private let titleLabel = PassiveLabel(labelWithString: "")
    private let pinIndicator = NSView()
    private let actionBar = NSView()
    private var actionButtons: [NSButton] = []
    private let paperclipView = NSImageView()
    private let stackLabel = PassiveLabel(labelWithString: "")
    private let previousPageButton = NSButton(title: "‹", target: nil, action: nil)
    private let nextPageButton = NSButton(title: "›", target: nil, action: nil)
    private var excerptLabel: NSTextField?
    private var todoRows: [TodoRowView] = []
    private(set) var todoEditField: NSTextField?
    private(set) var editingTodoIndex: Int?
    private var isCancellingTodoEdit = false
    private let todoProgressView = TodoProgressView()
    private let todoProgressLabel = PassiveLabel(labelWithString: "")
    private let todoListView = NSView()
    private let todoScrollIndicator = TodoScrollIndicatorView()
    private var todoScrollOffset: CGFloat = 0
    private let applicationStatusLabel = PassiveLabel(labelWithString: "")
    private let linkURLLabel = PassiveLabel(labelWithString: "")
    private var recentRows: [RecentFileRowView] = []
    private var recentEmptyLabel: PassiveLabel?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var todoDragIndex: Int?
    private var todoDragOriginIndex: Int?
    private var todoDragOrder: [TodoItem]?

    var todoProgressFraction: CGFloat { todoProgressView.progress }
    var recentRowTitles: [String] { recentRows.map(\.file.title) }
    var applicationStatusText: String { applicationStatusLabel.stringValue }
    var linkText: String { linkURLLabel.stringValue }
    var isRecentEmptyStateVisible: Bool { recentEmptyLabel.map { !$0.isHidden } ?? false }

    deinit {
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    private var trackingArea: NSTrackingArea?
    private var renderedKind: ShelfItemKind
    private var renderedPath: String?
    private enum DragMode { case reorder, external, rowReorder }
    private var didDrag = false
    private var dragMode: DragMode?
    private var hasArrived = false
    private var isHovering = false
    private var mouseDownPoint = NSPoint.zero
    private let baseTilt: CGFloat
    private var isEditingNote = false
    private var noteScrollView: NSScrollView?
    private var noteTextView: InlineNoteTextView?
    private var notePlaceholder: NSTextField?
    private var saveNoteButton: NSButton?
    private var cancelNoteButton: NSButton?
    private var editHintLabel: NSTextField?

    init(item: ShelfItem, store: ShelfStore) {
        itemID = item.id
        self.store = store
        actions = ShelfCardActionController(itemID: item.id, store: store)
        renderedKind = item.kind
        renderedPath = item.path
        let tilts: [CGFloat] = [-0.012, 0.008, -0.006, 0.01, 0.003]
        baseTilt = tilts[abs(item.id.uuidString.hashValue) % tilts.count]
        super.init(frame: NSRect(origin: .zero, size: CardMetrics.size(for: item)))
        actions.onOpenRecentFiles = { [weak self] in
            self?.containerView?.onAction?(.openRecentFiles)
        }
        actions.onEditInlineNote = { [weak self] in
            self?.beginNoteEditing()
        }
        wantsLayer = true
        layer?.cornerRadius = 16
        layer?.borderWidth = 0.8
        layer?.borderColor = NSColor.white.withAlphaComponent(0.65).cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.18
        layer?.shadowOffset = CGSize(width: 0, height: -6)
        layer?.shadowRadius = 12
        layer?.masksToBounds = false
        layer?.transform = CATransform3DMakeRotation(baseTilt, 0, 0, 1)
        toolTip = "\(toolTipText(for: item))\n拖拽移动，Option + 拖拽叠放"

        let color: NSColor
        switch item.kind {
        case .note: color = NSColor(calibratedRed: 1.0, green: 0.95, blue: 0.73, alpha: 1)
        case .image: color = NSColor(calibratedRed: 0.91, green: 0.95, blue: 0.99, alpha: 1)
        case .folder: color = NSColor(calibratedRed: 0.93, green: 0.95, blue: 0.99, alpha: 1)
        case .file: color = NSColor(calibratedWhite: 0.985, alpha: 1)
        case .application: color = NSColor(calibratedRed: 0.95, green: 0.93, blue: 0.99, alpha: 1)
        case .recentFiles: color = NSColor(calibratedRed: 0.90, green: 0.96, blue: 0.99, alpha: 1)
        case .todo: color = NSColor(calibratedRed: 0.91, green: 0.98, blue: 0.91, alpha: 1)
        case .link: color = NSColor(calibratedRed: 0.90, green: 0.93, blue: 1.0, alpha: 1)
        }
        layer?.backgroundColor = color.cgColor

        imageView.frame = NSRect(x: 12, y: 62, width: 126, height: 76)
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.imageAlignment = .alignCenter
        imageView.wantsLayer = true
        imageView.layer?.cornerRadius = 12
        imageView.layer?.masksToBounds = true
        imageView.layer?.borderWidth = 0.5
        imageView.layer?.borderColor = NSColor.black.withAlphaComponent(0.08).cgColor
        addSubview(imageView)

        titleLabel.stringValue = item.title
        titleLabel.frame = item.kind == .todo
            ? NSRect(x: 12, y: 12, width: bounds.width - 24, height: 20)
            : NSRect(x: 8, y: 28, width: bounds.width - 16, height: 34)
        titleLabel.font = DesignTokens.Typography.cardTitle
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.maximumNumberOfLines = item.kind == .todo ? 1 : 2
        titleLabel.alignment = .center
        titleLabel.isHidden = item.kind == .note || item.kind == .todo
        addSubview(titleLabel)

        if item.kind == .todo {
            imageView.isHidden = true
            titleLabel.isHidden = true
        } else if item.kind == .note || item.kind == .recentFiles {
            let excerpt = PassiveLabel(wrappingLabelWithString: excerptText(for: item))
            excerpt.alignment = .left
            excerpt.maximumNumberOfLines = 4
            excerptLabel = excerpt
            addSubview(excerpt)
            if item.kind == .recentFiles {
                imageView.isHidden = true
                excerpt.isHidden = true
            } else {
                imageView.isHidden = true
                excerpt.frame = item.kind == .note
                    ? NSRect(
                        x: CardMetrics.noteTextInset,
                        y: CardMetrics.noteTextBottomInset,
                        width: bounds.width - CardMetrics.noteTextInset * 2,
                        height: bounds.height - CardMetrics.noteTextTopInset - CardMetrics.noteTextBottomInset
                    )
                    : NSRect(x: 15, y: 62, width: 120, height: 76)
                excerpt.font = DesignTokens.Typography.cardBody
                if item.kind == .note {
                    excerpt.maximumNumberOfLines = 0
                    excerpt.lineBreakMode = .byTruncatingTail
                    excerpt.attributedStringValue = notePreview(for: item)
                } else {
                    excerpt.textColor = NSColor(calibratedRed: 0.25, green: 0.22, blue: 0.15, alpha: 1)
                }
            }
        } else if item.kind == .link {
            imageView.frame = NSRect(x: (bounds.width - 56) / 2, y: 72, width: 56, height: 56)
            imageView.layer?.cornerRadius = 16
            linkURLLabel.frame = NSRect(x: 10, y: 10, width: bounds.width - 20, height: 14)
            linkURLLabel.font = .systemFont(ofSize: 10, weight: .medium)
            linkURLLabel.alignment = .center
            linkURLLabel.lineBreakMode = .byTruncatingMiddle
            linkURLLabel.stringValue = item.path ?? ""
            linkURLLabel.textColor = AppearanceController.shared.bodyTextColor(for: .link).withAlphaComponent(0.7)
            addSubview(linkURLLabel)
            configureImage(for: item)
        } else if item.kind == .file || item.kind == .image {
            titleLabel.frame = NSRect(x: 8, y: 30, width: bounds.width - 16, height: 30)
            imageView.frame = NSRect(x: 12, y: 76, width: bounds.width - 24, height: 62)
            let metadata = PassiveLabel(labelWithString: excerptText(for: item))
            metadata.alignment = .center
            metadata.lineBreakMode = .byTruncatingMiddle
            metadata.font = .systemFont(ofSize: 10.5, weight: .medium)
            metadata.textColor = NSColor.secondaryLabelColor
            metadata.frame = NSRect(x: 10, y: 58, width: bounds.width - 20, height: 14)
            excerptLabel = metadata
            addSubview(metadata)
            configureImage(for: item)
        } else {
            configureImage(for: item)
        }

        pinIndicator.frame = NSRect(x: bounds.width - 18, y: bounds.height - 27, width: 8, height: 8)
        pinIndicator.wantsLayer = true
        pinIndicator.layer?.cornerRadius = 4
        pinIndicator.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
        pinIndicator.isHidden = !item.isPinned
        addSubview(pinIndicator)

        let buttonSize = DesignTokens.Control.actionButtonSize
        let barWidth = buttonSize * 4 + DesignTokens.Control.actionBarButtonGap * 3 + 8
        actionBar.frame = NSRect(
            x: (bounds.width - barWidth) / 2,
            y: DesignTokens.Control.actionBarBottomInset,
            width: barWidth,
            height: DesignTokens.Control.actionBarHeight
        )
        actionBar.wantsLayer = true
        actionBar.layer?.cornerRadius = DesignTokens.Radius.actionBar
        actionBar.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.8).cgColor
        actionBar.layer?.borderWidth = 0.5
        actionBar.layer?.borderColor = NSColor.black.withAlphaComponent(0.07).cgColor
        actionBar.layer?.shadowColor = NSColor.black.cgColor
        actionBar.layer?.shadowOpacity = 0.08
        actionBar.layer?.shadowRadius = 3
        actionBar.layer?.shadowOffset = CGSize(width: 0, height: -1)
        actionBar.alphaValue = 0
        actionBar.isHidden = true
        addSubview(actionBar)

        let barActions: [(symbol: String, title: String, action: Selector)] = [
            (primarySymbol(for: item.kind), "主要操作", #selector(runPrimaryAction)),
            ("bell", "设置提醒", #selector(editReminder)),
            ("archivebox", "归档", #selector(archiveCard)),
            ("ellipsis", "更多操作", #selector(showMoreActions))
        ]
        for (index, entry) in barActions.enumerated() {
            let button = NSButton()
            button.frame = NSRect(
                x: 4 + CGFloat(index) * (buttonSize + DesignTokens.Control.actionBarButtonGap),
                y: (DesignTokens.Control.actionBarHeight - buttonSize) / 2,
                width: buttonSize,
                height: buttonSize
            )
            button.isBordered = false
            button.bezelStyle = .regularSquare
            button.image = NSImage(systemSymbolName: entry.symbol, accessibilityDescription: entry.title)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(
                    pointSize: DesignTokens.Typography.actionIcon,
                    weight: DesignTokens.Typography.actionWeight
                ))
            button.contentTintColor = NSColor(calibratedWhite: 0.28, alpha: 1)
            button.toolTip = entry.title
            button.target = self
            button.action = entry.action
            actionBar.addSubview(button)
            actionButtons.append(button)
        }

        previousPageButton.frame = NSRect(x: 12, y: 55, width: 22, height: 20)
        previousPageButton.target = self
        previousPageButton.action = #selector(previousPage)
        nextPageButton.frame = NSRect(x: bounds.width - 34, y: 55, width: 22, height: 20)
        nextPageButton.target = self
        nextPageButton.action = #selector(nextPage)
        for button in [previousPageButton, nextPageButton] {
            button.isBordered = false
            button.font = .systemFont(ofSize: 17, weight: .semibold)
            addSubview(button)
        }
        stackLabel.frame = NSRect(x: bounds.midX - 20, y: 56, width: 40, height: 16)
        stackLabel.alignment = .center
        stackLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
        addSubview(stackLabel)
        if item.kind == .todo {
            previousPageButton.frame.origin.y = 9
            nextPageButton.frame.origin.y = 9
            stackLabel.frame.origin.y = 10
            stackLabel.isHidden = true
        }

        paperclipView.frame = CardMetrics.paperclipFrame(for: bounds.size)
        paperclipView.imageScaling = .scaleProportionallyUpOrDown
        paperclipView.image = NSImage(systemSymbolName: "paperclip", accessibilityDescription: "回形针")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 40, weight: .regular))
        paperclipView.contentTintColor = item.isPinned
            ? NSColor(calibratedWhite: 0.25, alpha: 1)
            : NSColor(calibratedWhite: 0.38, alpha: 1)
        paperclipView.wantsLayer = true
        paperclipView.frameCenterRotation = 45
        paperclipView.layer?.shadowColor = NSColor.black.cgColor
        paperclipView.layer?.shadowOpacity = 0.22
        paperclipView.layer?.shadowRadius = 2
        paperclipView.layer?.shadowOffset = CGSize(width: 0, height: -1)
        addSubview(paperclipView)

        if item.kind == .todo {
            todoListView.wantsLayer = true
            todoListView.layer?.masksToBounds = true
            addSubview(todoListView)
            todoScrollIndicator.isHidden = true
            todoScrollIndicator.onDrag = { [weak self] delta in
                guard let self else { return }
                let listHeight = self.todoListView.frame.height
                let indicatorHeight = max(1, self.todoScrollIndicator.frame.height)
                let maximum = self.maxTodoScrollOffset
                guard maximum > 0, listHeight > indicatorHeight else { return }
                self.setTodoScrollOffset(self.todoScrollOffset - delta * (maximum / (listHeight - indicatorHeight)))
            }
            addSubview(todoScrollIndicator)
            todoProgressView.frame = NSRect(x: 12, y: 132, width: 22, height: 22)
            addSubview(todoProgressView)
            todoProgressLabel.frame = NSRect(x: 38, y: 137, width: 56, height: 15)
            todoProgressLabel.font = .systemFont(ofSize: 11, weight: .medium)
            addSubview(todoProgressLabel)
        }

        if item.kind == .application {
            applicationStatusLabel.frame = NSRect(x: 8, y: 8, width: bounds.width - 16, height: 14)
            applicationStatusLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
            applicationStatusLabel.alignment = .center
            addSubview(applicationStatusLabel)
            updateApplicationStatus()
            observeApplicationChanges()
        }

        updateStackControls()
        applyAppearance(for: item)
        if item.kind == .todo {
            configureTodoRows()
        }
        if item.kind == .recentFiles {
            configureRecentRows()
        }
    }

    private func toolTipText(for item: ShelfItem) -> String {
        switch item.kind {
        case .note: return "单击即可编辑"
        case .todo: return "点圆圈完成 · 点文字修改 · 悬停 ＋ 新增"
        case .recentFiles: return "单击条目打开 · 右键显示菜单"
        case .link:
            if let url = item.url { return "单击在浏览器打开 · \(url.absoluteString)" }
            return "单击在浏览器打开"
        case .application:
            if let url = item.url,
               let version = Bundle(url: url)?.infoDictionary?["CFBundleShortVersionString"] as? String {
                return "单击打开 \(item.title) · 版本 \(version)"
            }
            return "单击打开 \(item.title)"
        default: return "单击打开 · ⌥ 单击快速预览"
        }
    }

    private func excerptText(for item: ShelfItem) -> String {
        switch item.kind {
        case .recentFiles:
            let names = store.sortedRecentFiles.prefix(3).map(\.title)
            return names.isEmpty ? "暂无最近文件" : names.joined(separator: "\n")
        case .file, .image:
            return fileSummary(for: item)
        default:
            return item.text ?? ""
        }
    }

    private static let modifiedFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter
    }()

    private func fileSummary(for item: ShelfItem) -> String {
        guard let url = item.url else { return item.text ?? "" }
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        var parts: [String] = []
        if item.kind == .image,
           let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let width = properties[kCGImagePropertyPixelWidth] as? Int,
           let height = properties[kCGImagePropertyPixelHeight] as? Int {
            parts.append("\(width)×\(height)")
        }
        if let size = values?.fileSize {
            parts.append(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
        }
        if let date = values?.contentModificationDate {
            parts.append(Self.modifiedFormatter.string(from: date))
        }
        let metadata = parts.joined(separator: " · ")
        let text = (item.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return metadata.isEmpty ? text : metadata
    }

    private func notePreview(for item: ShelfItem) -> NSAttributedString {
        let color = AppearanceController.shared.bodyTextColor(for: .note)
        let text = item.text ?? ""
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return NSAttributedString(string: "双击写点什么…", attributes: [
                .font: DesignTokens.Typography.cardBody,
                .foregroundColor: color.withAlphaComponent(0.4)
            ])
        }
        return NoteMarkdown.render(text, color: color)
    }

    private func layoutNoteText() {
        guard let excerptLabel, renderedKind == .note else { return }
        excerptLabel.frame = NSRect(
            x: CardMetrics.noteTextInset,
            y: CardMetrics.noteTextBottomInset,
            width: max(0, bounds.width - CardMetrics.noteTextInset * 2),
            height: max(0, bounds.height - CardMetrics.noteTextTopInset - CardMetrics.noteTextBottomInset)
        )
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        layoutNoteText()
        layoutTodoGeometry()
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
        if item.kind == .note {
            excerptLabel?.attributedStringValue = notePreview(for: item)
        } else {
            excerptLabel?.textColor = .secondaryLabelColor
        }
        updateStackControls()
    }

    func refresh(with item: ShelfItem) {
        guard !isEditingNote else { return }
        toolTip = "\(toolTipText(for: item))\n拖拽移动，Option + 拖拽叠放"
        titleLabel.stringValue = item.title
        titleLabel.isHidden = item.kind == .todo || item.kind == .note
        if item.kind == .note {
            excerptLabel?.attributedStringValue = notePreview(for: item)
        } else if item.kind == .recentFiles {
            configureRecentRows()
        } else {
            excerptLabel?.stringValue = excerptText(for: item)
        }
        pinIndicator.isHidden = !item.isPinned
        applyAppearance(for: item)
        if item.kind == .todo {
            configureTodoRows()
        }
        if item.kind == .application {
            updateApplicationStatus()
        }
        if item.kind == .link {
            linkURLLabel.stringValue = item.path ?? ""
        }
        guard renderedPath != item.path || renderedKind != item.kind else { return }
        renderedPath = item.path
        renderedKind = item.kind
        imageView.image = nil
        configureImage(for: item)
    }

    private(set) var isFilteredOut = false
    private var isKeyboardSelected = false

    func setFilteredOut(_ value: Bool) {
        guard isFilteredOut != value else { return }
        isFilteredOut = value
        alphaValue = value ? 0.26 : 1
        if value {
            isHovering = false
            updateHover()
        }
    }

    func setKeyboardSelected(_ selected: Bool) {
        guard isKeyboardSelected != selected else { return }
        isKeyboardSelected = selected
        guard let layer else { return }
        layer.borderWidth = selected ? 2 : 0.8
        layer.borderColor = selected
            ? NSColor.controlAccentColor.withAlphaComponent(0.9).cgColor
            : NSColor.white.withAlphaComponent(0.65).cgColor
        if selected {
            let pulse = CABasicAnimation(keyPath: "borderWidth")
            pulse.fromValue = 3.5
            pulse.toValue = 2
            pulse.duration = 0.18
            layer.add(pulse, forKey: "selection-pulse")
        }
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
        guard !isFilteredOut else { return }
        updateHover()
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        NotificationCenter.default.post(name: Notification.Name.shelflineCardHoverDidChange, object: nil)
        updateHover()
    }

    private func updateHover(pressed: Bool = false) {
        guard !isEditingNote else {
            updateActionBar(visible: false)
            return
        }
        let scale: CGFloat = pressed ? DesignTokens.Control.pressedScale : (isHovering ? DesignTokens.Control.hoverScale : 1)
        var transform = CATransform3DMakeRotation(isHovering ? 0 : baseTilt, 0, 0, 1)
        transform = CATransform3DScale(transform, scale, scale, 1)
        guard let layer else { return }
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = layer.presentation()?.transform ?? layer.transform
        animation.toValue = transform
        animation.duration = pressed ? DesignTokens.Motion.press : DesignTokens.Motion.hover
        layer.transform = transform
        layer.add(animation, forKey: "hover-transform")
        updateActionBar(visible: isHovering && !pressed)
    }

    private func updateActionBar(visible: Bool) {
        guard !actionBar.isHidden || visible else { return }
        if visible { actionBar.isHidden = false }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = DesignTokens.Motion.actionBarFade
            actionBar.animator().alphaValue = visible ? 1 : 0
        } completionHandler: { [weak self] in
            guard let self, !self.isHovering, !self.isEditingNote else { return }
            self.actionBar.isHidden = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        if store.item(id: itemID)?.kind == .note {
            NSColor(calibratedRed: 0.35, green: 0.48, blue: 0.62, alpha: 0.15).setStroke()
            for y in stride(
                from: CardMetrics.noteTextBottomInset - 4,
                through: bounds.height - CardMetrics.noteTextTopInset - 4,
                by: CGFloat(20)
            ) {
                let line = NSBezierPath()
                line.move(to: NSPoint(x: 18, y: y))
                line.line(to: NSPoint(x: bounds.width - 18, y: y))
                line.lineWidth = 0.7
                line.stroke()
            }
        }

    }

    private func configureRecentRows() {
        guard renderedKind == .recentFiles else { return }
        let files = Array(store.sortedRecentFiles.prefix(4))
        if files.map(\.id) != recentRows.map(\.file.id) {
            for row in recentRows {
                row.removeFromSuperview()
            }
            recentRows.removeAll()
            let rowHeight = RecentFileRowView.rowHeight
            let width = max(60, bounds.width - 24)
            for (index, file) in files.enumerated() {
                let row = RecentFileRowView(file: file, width: width)
                row.frame = NSRect(
                    x: 12,
                    y: 138 - CGFloat(index) * (rowHeight + 2),
                    width: width,
                    height: rowHeight
                )
                addSubview(row, positioned: .below, relativeTo: paperclipView)
                recentRows.append(row)
            }
        }

        let emptyLabel: PassiveLabel
        if let existing = recentEmptyLabel {
            emptyLabel = existing
        } else {
            let label = PassiveLabel(labelWithString: "暂无最近文件\n拖入文件后会出现在这里")
            label.alignment = .center
            label.font = .systemFont(ofSize: 11)
            label.textColor = .secondaryLabelColor
            label.maximumNumberOfLines = 2
            addSubview(label, positioned: .below, relativeTo: paperclipView)
            recentEmptyLabel = label
            emptyLabel = label
        }
        emptyLabel.frame = NSRect(x: 18, y: 96, width: max(40, bounds.width - 36), height: 34)
        emptyLabel.isHidden = !files.isEmpty
    }

    private func recentRow(at point: NSPoint) -> RecentFileRowView? {
        recentRows.first { $0.frame.contains(point) }
    }

    private func observeApplicationChanges() {
        guard workspaceObservers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification
        ]
        for name in names {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.updateApplicationStatus()
            })
        }
    }

    private func updateApplicationStatus() {
        guard renderedKind == .application, let url = store.item(id: itemID)?.url else {
            applicationStatusLabel.stringValue = ""
            return
        }
        let target = url.standardizedFileURL
        let isRunning = NSWorkspace.shared.runningApplications.contains {
            $0.bundleURL?.standardizedFileURL == target
        }
        applicationStatusLabel.stringValue = isRunning ? "● 运行中" : "单击打开"
        applicationStatusLabel.textColor = isRunning
            ? NSColor.systemGreen
            : AppearanceController.shared.titleColor.withAlphaComponent(0.5)
    }

    private func configureImage(for item: ShelfItem) {
        if item.kind == .link {
            imageView.image = NSImage(systemSymbolName: "link", accessibilityDescription: "链接")?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 26, weight: .semibold))
            imageView.contentTintColor = AppearanceController.shared.bodyTextColor(for: .link).withAlphaComponent(0.8)
            imageView.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.55).cgColor
            return
        }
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

    /// 拖拽时轻微抬升卡片，让“正在移动的是这一张”一眼可见。
    func setDraggingLift(_ lifted: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.shadowOpacity = lifted ? 0.3 : 0.18
        layer?.shadowRadius = lifted ? 20 : 12
        layer?.shadowOffset = CGSize(width: 0, height: lifted ? -12 : -6)
        CATransaction.commit()
    }

    override func mouseDown(with event: NSEvent) {
        guard !isEditingNote, !isFilteredOut else { return }
        mouseDownPoint = convert(event.locationInWindow, from: nil)
        didDrag = false
        dragMode = nil
        todoDragOrder = nil
        todoDragIndex = editingTodoIndex == nil ? todoIndex(at: mouseDownPoint) : nil
        todoDragOriginIndex = todoDragIndex
        updateHover(pressed: true)
    }

    override func mouseDragged(with event: NSEvent) {
        guard !isEditingNote, !isFilteredOut, dragMode != .external, let item = store.item(id: itemID) else { return }
        let point = convert(event.locationInWindow, from: nil)
        if todoDragIndex != nil {
            if !didDrag {
                guard hypot(point.x - mouseDownPoint.x, point.y - mouseDownPoint.y) > 4 else { return }
                didDrag = true
                dragMode = .rowReorder
                todoDragOrder = item.todos ?? []
            }
            updateTodoRowDrag(to: point)
            return
        }
        if !didDrag {
            guard hypot(point.x - mouseDownPoint.x, point.y - mouseDownPoint.y) > 4 else { return }
            didDrag = true
            dragMode = .reorder
            NotificationCenter.default.post(name: Notification.Name.shelflineCardReorderDidBegin, object: nil)
            containerView?.beginReorder(
                id: itemID,
                at: containerView?.convert(mouseDownPoint, from: self) ?? mouseDownPoint,
                allowsMerge: event.modifierFlags.contains(.option)
            )
        }

        let containerPoint = containerView?.convert(point, from: self) ?? point
        if let container = containerView,
           containerPoint.y < -18 || containerPoint.y > container.bounds.height + 18 {
            startExternalDrag(with: event, item: item)
        } else {
            containerView?.updateReorder(
                id: itemID,
                at: containerPoint,
                allowsMerge: event.modifierFlags.contains(.option)
            )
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
        guard !isEditingNote else { return }
        updateHover()
        if dragMode == .rowReorder {
            let origin = todoDragOriginIndex
            let target = todoDragIndex
            todoDragOrder = nil
            todoDragOriginIndex = nil
            todoDragIndex = nil
            didDrag = false
            dragMode = nil
            if let origin, let target, origin != target {
                moveTodoRow(from: origin, to: target)
            }
            return
        }
        todoDragIndex = nil
        todoDragOriginIndex = nil
        todoDragOrder = nil
        if didDrag, dragMode == .reorder {
            containerView?.finishReorder(id: itemID, merge: event.modifierFlags.contains(.option))
            NotificationCenter.default.post(name: Notification.Name.shelflineCardReorderDidEnd, object: nil)
            didDrag = false
            dragMode = nil
            return
        }
        guard !didDrag, let item = store.item(id: itemID) else { return }
        if item.kind == .todo {
            let point = convert(event.locationInWindow, from: nil)
            _ = handleTodoClick(at: point)
            return
        }
        if item.kind == .recentFiles {
            if let row = recentRow(at: convert(event.locationInWindow, from: nil)) {
                row.open()
                return
            }
        }
        if event.modifierFlags.contains(.option), item.kind != .link, item.url != nil {
            actions.preview()
            return
        }
        performPrimaryAction(for: item)
    }

    private func performPrimaryAction(for item: ShelfItem) {
        switch item.kind {
        case .note: actions.editNote()
        case .todo: addTodoRow()
        case .recentFiles: actions.openRecentFiles()
        default: actions.open()
        }
    }

    private func primarySymbol(for kind: ShelfItemKind) -> String {
        switch kind {
        case .note: return "square.and.pencil"
        case .todo: return "plus"
        case .recentFiles: return "list.bullet"
        case .application: return "arrow.up.forward.app"
        case .link: return "safari"
        default: return "eye"
        }
    }

    @objc private func runPrimaryAction() {
        guard let item = store.item(id: itemID) else { return }
        performPrimaryAction(for: item)
    }

    @objc private func editReminder() {
        actions.setReminder()
    }

    @objc private func archiveCard() {
        actions.archive()
    }

    @objc private func showMoreActions(_ sender: NSButton) {
        guard let item = store.item(id: itemID), let event = NSApp.currentEvent else { return }
        NSMenu.popUpContextMenu(actions.menu(for: item), with: event, for: sender)
    }

    // MARK: - Todo rows

    private static let todoRowHeight = CardMetrics.todoRowHeight

    func toggleTodo(at index: Int) {
        guard var todos = store.item(id: itemID)?.todos, todos.indices.contains(index) else { return }
        todos[index].isCompleted.toggle()
        store.updateTodos(id: itemID, todos: todos)
        configureTodoRows()
    }

    func removeTodo(at index: Int) {
        guard var todos = store.item(id: itemID)?.todos, todos.indices.contains(index) else { return }
        todos.remove(at: index)
        store.updateTodos(id: itemID, todos: todos)
        configureTodoRows()
    }

    func moveTodoRow(from: Int, to: Int) {
        guard var todos = store.item(id: itemID)?.todos,
              todos.indices.contains(from),
              todos.indices.contains(to),
              from != to else { return }
        let moved = todos.remove(at: from)
        todos.insert(moved, at: to)
        store.updateTodos(id: itemID, todos: todos)
        configureTodoRows()
    }

    func addTodoRow() {
        guard var todos = store.item(id: itemID)?.todos else { return }
        todos.append(TodoItem(text: ""))
        store.updateTodos(id: itemID, todos: todos)
        configureTodoRows()
        beginTodoEdit(at: todos.count - 1)
    }

    func handleTodoClick(at point: NSPoint) -> Bool {
        guard renderedKind == .todo else { return false }
        if editingTodoIndex != nil {
            commitTodoEdit()
        }
        let listPoint = todoListView.convert(point, from: self)
        for row in todoRows where row.frame.contains(listPoint) {
            switch row.role {
            case .todo(let index):
                beginTodoEdit(at: index)
            case .addNew:
                addTodoRow()
            }
            return true
        }
        return false
    }

    private func todoIndex(at point: NSPoint) -> Int? {
        let listPoint = todoListView.convert(point, from: self)
        for row in todoRows {
            if case .todo(let index) = row.role, row.frame.contains(listPoint) {
                return index
            }
        }
        return nil
    }

    private func updateTodoRowDrag(to point: NSPoint) {
        guard let source = todoDragIndex, var order = todoDragOrder else { return }
        let listPoint = todoListView.convert(point, from: self)
        let listHeight = todoListView.frame.height
        if listPoint.y < 18 {
            setTodoScrollOffset(todoScrollOffset - 6)
        } else if listPoint.y > listHeight - 18 {
            setTodoScrollOffset(todoScrollOffset + 6)
        }
        var target = source
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for row in todoRows {
            guard case .todo(let index) = row.role else { continue }
            let distance = abs(row.frame.midY - listPoint.y)
            if distance < bestDistance {
                bestDistance = distance
                target = index
            }
        }
        guard target != source, order.indices.contains(source) else { return }
        let moved = order.remove(at: source)
        order.insert(moved, at: min(target, order.count))
        todoDragOrder = order
        todoDragIndex = target
        configureTodoRows()
    }

    func beginTodoEdit(at index: Int) {
        guard editingTodoIndex == nil,
              let item = store.item(id: itemID),
              let todos = item.todos,
              todos.indices.contains(index),
              let row = todoRows.first(where: { $0.role == .todo(index: index) }) else { return }
        scrollTodoRowIntoView(index: index)
        editingTodoIndex = index
        isCancellingTodoEdit = false
        let field = NSTextField(frame: NSRect(x: 24, y: 3, width: row.bounds.width - 56, height: 20))
        field.stringValue = todos[index].text
        field.isEditable = true
        field.isSelectable = true
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 13.5)
        field.textColor = AppearanceController.shared.bodyTextColor(for: .todo)
        field.lineBreakMode = .byClipping
        field.maximumNumberOfLines = 1
        field.delegate = self
        row.label.isHidden = true
        row.addSubview(field)
        todoEditField = field
        NotificationCenter.default.post(name: .shelflineCardEditingDidBegin, object: itemID.uuidString)
        DispatchQueue.main.async { [weak self, weak field] in
            guard let field else { return }
            self?.window?.makeFirstResponder(field)
        }
    }

    func commitTodoEdit(insertNext: Bool = false) {
        guard let field = todoEditField, let index = editingTodoIndex else { return }
        editingTodoIndex = nil
        todoEditField = nil
        field.removeFromSuperview()
        let cancelled = isCancellingTodoEdit
        isCancellingTodoEdit = false
        if cancelled {
            var todos = store.item(id: itemID)?.todos ?? []
            if todos.indices.contains(index),
               todos[index].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                todos.remove(at: index)
                store.updateTodos(id: itemID, todos: todos)
            }
            configureTodoRows()
            NotificationCenter.default.post(name: .shelflineCardEditingDidEnd, object: itemID.uuidString)
            return
        }
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        var todos = store.item(id: itemID)?.todos ?? []
        var nextIndex: Int?
        if todos.indices.contains(index) {
            if text.isEmpty {
                todos.remove(at: index)
            } else {
                todos[index].text = text
                if insertNext {
                    todos.insert(TodoItem(text: ""), at: index + 1)
                    nextIndex = index + 1
                }
            }
            store.updateTodos(id: itemID, todos: todos)
        }
        configureTodoRows()
        if let nextIndex {
            beginTodoEdit(at: nextIndex)
        } else {
            NotificationCenter.default.post(name: .shelflineCardEditingDidEnd, object: itemID.uuidString)
        }
    }

    func cancelTodoEdit() {
        guard todoEditField != nil else { return }
        isCancellingTodoEdit = true
        window?.makeFirstResponder(nil)
        if todoEditField != nil {
            commitTodoEdit()
        }
    }

    private func configureTodoRows() {
        guard renderedKind == .todo, editingTodoIndex == nil else { return }
        todoRows.forEach { $0.removeFromSuperview() }
        todoRows = []
        let todos = todoDragOrder ?? store.item(id: itemID)?.todos ?? []
        let tint = AppearanceController.shared.bodyTextColor(for: .todo)
        let rowWidth = max(0, bounds.width - 28)

        updateTodoProgress(todos: todos, tint: tint)

        for index in todos.indices {
            let row = TodoRowView(role: .todo(index: index), todo: todos[index], width: rowWidth, tint: tint)
            row.onToggle = { [weak self] in self?.toggleTodo(at: index) }
            row.onDelete = { [weak self] in self?.removeTodo(at: index) }
            row.onSetDue = { [weak self] date in self?.setTodoDue(at: index, date: date) }
            todoListView.addSubview(row)
            todoRows.append(row)
        }
        let addRow = TodoRowView(role: .addNew, todo: nil, width: rowWidth, tint: tint)
        todoListView.addSubview(addRow)
        todoRows.append(addRow)

        layoutTodoGeometry()
    }

    // MARK: - Todo scrolling layout

    private var todoContentHeight: CGFloat {
        CGFloat(todoRows.count) * CardMetrics.todoRowHeight
    }

    private var maxTodoScrollOffset: CGFloat {
        max(0, todoContentHeight - todoListView.frame.height)
    }

    private func layoutTodoGeometry() {
        guard renderedKind == .todo else { return }
        todoListView.frame = NSRect(
            x: 8,
            y: CardMetrics.todoBottomInset,
            width: max(0, bounds.width - 16),
            height: max(0, bounds.height - CardMetrics.todoHeaderHeight - CardMetrics.todoBottomInset)
        )
        todoProgressView.frame = NSRect(x: 12, y: bounds.height - 34, width: 22, height: 22)
        todoProgressLabel.frame = NSRect(x: 38, y: bounds.height - 29, width: 56, height: 15)
        pinIndicator.frame = NSRect(x: bounds.width - 18, y: bounds.height - 27, width: 8, height: 8)
        paperclipView.frame = CardMetrics.paperclipFrame(for: bounds.size)
        todoScrollOffset = min(todoScrollOffset, maxTodoScrollOffset)
        layoutTodoRows()
    }

    private func layoutTodoRows() {
        let listHeight = todoListView.frame.height
        let rowWidth = max(0, todoListView.frame.width - 12)
        for (rank, row) in todoRows.enumerated() {
            row.frame = NSRect(
                x: 6,
                y: listHeight - CGFloat(rank + 1) * CardMetrics.todoRowHeight + todoScrollOffset,
                width: rowWidth,
                height: CardMetrics.todoRowHeight
            )
        }
        updateTodoScrollIndicator()
    }

    private func setTodoScrollOffset(_ value: CGFloat) {
        let clamped = min(maxTodoScrollOffset, max(0, value))
        guard abs(clamped - todoScrollOffset) > 0.01 else { return }
        todoScrollOffset = clamped
        layoutTodoRows()
    }

    private func scrollTodoRowIntoView(index: Int) {
        guard let rank = todoRows.firstIndex(where: { $0.role == .todo(index: index) }) else { return }
        let top = CGFloat(rank) * CardMetrics.todoRowHeight
        let bottom = top + CardMetrics.todoRowHeight
        var offset = todoScrollOffset
        if top < offset { offset = top }
        if bottom > offset + todoListView.frame.height { offset = bottom - todoListView.frame.height }
        setTodoScrollOffset(offset)
    }

    private func updateTodoScrollIndicator() {
        let maximum = maxTodoScrollOffset
        guard maximum > 0.5 else {
            todoScrollIndicator.isHidden = true
            return
        }
        let listHeight = todoListView.frame.height
        let height = max(28, listHeight * listHeight / max(todoContentHeight, 1))
        let progress = todoScrollOffset / maximum
        todoScrollIndicator.isHidden = false
        todoScrollIndicator.tint = AppearanceController.shared.bodyTextColor(for: .todo)
        todoScrollIndicator.frame = NSRect(
            x: bounds.width - 9,
            y: todoListView.frame.maxY - height - (listHeight - height) * progress,
            width: 4,
            height: height
        )
    }

    override func scrollWheel(with event: NSEvent) {
        guard renderedKind == .todo, !isFilteredOut, editingTodoIndex == nil else {
            super.scrollWheel(with: event)
            return
        }
        let point = convert(event.locationInWindow, from: nil)
        guard todoListView.frame.contains(point), maxTodoScrollOffset > 0.5 else {
            super.scrollWheel(with: event)
            return
        }
        let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 12
        guard abs(delta) > 0.01 else { return }
        setTodoScrollOffset(todoScrollOffset - delta)
    }

    private func updateTodoProgress(todos: [TodoItem], tint: NSColor) {
        let completed = todos.filter(\.isCompleted).count
        todoProgressView.isHidden = todos.isEmpty
        todoProgressLabel.isHidden = todos.isEmpty
        todoProgressView.progress = todos.isEmpty ? 0 : CGFloat(completed) / CGFloat(todos.count)
        todoProgressView.tint = tint
        todoProgressLabel.stringValue = "\(completed)/\(todos.count)"
        todoProgressLabel.textColor = tint.withAlphaComponent(0.55)
        todoProgressLabel.toolTip = "已完成 \(completed) 项，共 \(todos.count) 项"
    }

    func setTodoDue(at index: Int, date: Date?) {
        guard var todos = store.item(id: itemID)?.todos, todos.indices.contains(index) else { return }
        todos[index].dueDate = date
        store.updateTodos(id: itemID, todos: todos)
        configureTodoRows()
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
        guard !isEditingNote, event.stage == 2, !didDrag,
              let item = store.item(id: itemID), item.kind != .link,
              let url = item.url else { return }
        QuickLookPreview.shared.show(url)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let item = store.item(id: itemID) else { return nil }
        if item.kind == .recentFiles,
           let row = recentRow(at: convert(event.locationInWindow, from: nil)) {
            return row.contextMenu()
        }
        return actions.menu(for: item)
    }

    override func viewWillMove(toSuperview newSuperview: NSView?) {
        super.viewWillMove(toSuperview: newSuperview)
        guard newSuperview == nil, isEditingNote else { return }
        isEditingNote = false
        NotificationCenter.default.post(name: .shelflineCardEditingDidEnd, object: itemID.uuidString)
    }

    func beginNoteEditing() {
        guard !isEditingNote,
              let item = store.item(id: itemID), item.kind == .note else { return }

        isEditingNote = true
        titleLabel.isHidden = true
        excerptLabel?.isHidden = true
        updateActionBar(visible: false)

        installInlineEditor()
        NotificationCenter.default.post(name: .shelflineCardEditingDidBegin, object: itemID.uuidString)
        needsDisplay = true

        window?.makeFirstResponder(noteTextView)
        DispatchQueue.main.async { [weak self] in
            guard let self, let textView = self.noteTextView else { return }
            self.window?.makeFirstResponder(textView)
        }
    }

    private func installInlineEditor() {
        guard let item = store.item(id: itemID) else { return }
        let appearance = AppearanceController.shared
        let inset: CGFloat = 14
        let editorFrame = NSRect(
            x: inset,
            y: 40,
            width: bounds.width - inset * 2,
            height: bounds.height - 40 - CardMetrics.noteTextTopInset
        )
        let bodyColor = appearance.bodyTextColor(for: .note)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4

        let textView = InlineNoteTextView(frame: NSRect(origin: .zero, size: editorFrame.size))
        textView.onCommit = { [weak self] in self?.finishNoteEditing(save: true) }
        textView.onCancel = { [weak self] in self?.finishNoteEditing(save: false) }
        textView.delegate = self
        textView.isRichText = false
        textView.drawsBackground = false
        textView.font = .systemFont(ofSize: 15)
        textView.textColor = bodyColor
        textView.insertionPointColor = appearance.titleColor
        textView.textContainerInset = NSSize(width: 5, height: 7)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = NSSize(width: 0, height: editorFrame.height)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: editorFrame.width, height: CGFloat.greatestFiniteMagnitude)
        textView.defaultParagraphStyle = paragraph
        textView.string = item.text ?? ""
        textView.textColor = bodyColor
        textView.typingAttributes = [
            .font: NSFont.systemFont(ofSize: 15),
            .foregroundColor: bodyColor,
            .paragraphStyle: paragraph
        ]
        if let storage = textView.textStorage, storage.length > 0 {
            storage.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: storage.length))
        }
        textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))

        let scrollView = NSScrollView(frame: editorFrame)
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.contentView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.verticalScrollElasticity = .allowed
        scrollView.documentView = textView
        addSubview(scrollView)
        noteScrollView = scrollView
        noteTextView = textView

        let placeholder = PassiveLabel(labelWithString: "写点什么…")
        placeholder.frame = NSRect(x: inset + 5, y: editorFrame.maxY - 24, width: 160, height: 18)
        placeholder.font = .systemFont(ofSize: 15)
        placeholder.textColor = bodyColor.withAlphaComponent(0.35)
        placeholder.alphaValue = 0
        addSubview(placeholder)
        notePlaceholder = placeholder

        let saveButton = makeEditorButton(symbol: "checkmark", toolTip: "保存（⌘↩）", color: bodyColor)
        saveButton.frame = NSRect(x: inset, y: 12, width: 24, height: 24)
        saveButton.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.11).cgColor
        saveButton.target = self
        saveButton.action = #selector(commitNoteEditing)
        addSubview(saveButton)
        saveNoteButton = saveButton

        let cancelButton = makeEditorButton(symbol: "xmark", toolTip: "取消（esc）", color: bodyColor)
        cancelButton.frame = NSRect(x: inset + 30, y: 12, width: 24, height: 24)
        cancelButton.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.06).cgColor
        cancelButton.target = self
        cancelButton.action = #selector(cancelNoteEditing)
        addSubview(cancelButton)
        cancelNoteButton = cancelButton

        let hint = PassiveLabel(labelWithString: "⌘↩ 保存 · esc 取消")
        hint.frame = NSRect(x: inset + 64, y: 15, width: 130, height: 16)
        hint.font = .systemFont(ofSize: 10, weight: .medium)
        hint.textColor = bodyColor.withAlphaComponent(0.45)
        addSubview(hint)
        editHintLabel = hint

        updateNotePlaceholder()
    }

    private func makeEditorButton(symbol: String, toolTip: String, color: NSColor) -> NSButton {
        let button = NSButton()
        button.isBordered = false
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: toolTip)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold))
        button.contentTintColor = color
        button.wantsLayer = true
        button.layer?.cornerRadius = 12
        button.toolTip = toolTip
        return button
    }

    private func updateNotePlaceholder() {
        guard let placeholder = notePlaceholder, let textView = noteTextView else { return }
        let isEmpty = textView.string.isEmpty
        placeholder.isHidden = !isEmpty
        guard isEmpty, placeholder.alphaValue < 1 else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            placeholder.animator().alphaValue = 1
        }
    }

    @objc private func commitNoteEditing() {
        finishNoteEditing(save: true)
    }

    @objc private func cancelNoteEditing() {
        finishNoteEditing(save: false)
    }

    private func finishNoteEditing(save: Bool) {
        guard isEditingNote else { return }
        let text = noteTextView?.string ?? ""
        let shouldSave = save && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        window?.makeFirstResponder(nil)

        noteScrollView?.removeFromSuperview()
        notePlaceholder?.removeFromSuperview()
        saveNoteButton?.removeFromSuperview()
        cancelNoteButton?.removeFromSuperview()
        editHintLabel?.removeFromSuperview()
        noteScrollView = nil
        noteTextView = nil
        notePlaceholder = nil
        saveNoteButton = nil
        cancelNoteButton = nil
        editHintLabel = nil

        titleLabel.isHidden = renderedKind == .note || renderedKind == .todo
        excerptLabel?.isHidden = false
        isEditingNote = false
        NotificationCenter.default.post(name: .shelflineCardEditingDidEnd, object: itemID.uuidString)
        needsDisplay = true
        updateHover()
        if shouldSave {
            store.updateNote(id: itemID, text: text)
        } else if (store.item(id: itemID)?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            store.remove(id: itemID)
        }
    }
}

extension ShelfCardView: NSTextViewDelegate {
    func textDidChange(_ notification: Notification) {
        updateNotePlaceholder()
    }
}

extension ShelfCardView: NSTextFieldDelegate {
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard control === todoEditField else { return false }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            cancelTodoEdit()
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            commitTodoEdit(insertNext: true)
            return true
        }
        return false
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        guard (obj.object as? NSControl) === todoEditField else { return }
        commitTodoEdit()
    }
}

private final class InlineNoteTextView: NSTextView {
    var onCommit: (() -> Void)?
    var onCancel: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        let isReturn = event.keyCode == 36 || event.keyCode == 76
        if isReturn, event.modifierFlags.contains(.command) {
            onCommit?()
            return
        }
        if event.keyCode == 53 {
            onCancel?()
            return
        }
        super.keyDown(with: event)
    }
}

private final class TodoRowView: NSView {
    enum Role: Equatable {
        case todo(index: Int)
        case addNew
    }

    let role: Role
    let label = PassiveLabel(labelWithString: "")
    var onToggle: (() -> Void)?
    var onDelete: (() -> Void)?
    var onSetDue: ((Date?) -> Void)?

    private let checkbox = TodoCheckboxButton()
    private let deleteButton = NSButton()
    private let dueLabel = PassiveLabel(labelWithString: "")
    private var trackingArea: NSTrackingArea?

    init(role: Role, todo: TodoItem?, width: CGFloat, tint: NSColor) {
        self.role = role
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 26))
        wantsLayer = true
        layer?.cornerRadius = 7

        switch role {
        case .todo:
            let todo = todo ?? TodoItem(text: "")
            checkbox.frame = NSRect(x: 4, y: 5, width: 16, height: 16)
            checkbox.tint = tint
            checkbox.isCompleted = todo.isCompleted
            checkbox.target = self
            checkbox.action = #selector(togglePressed)
            addSubview(checkbox)

            label.frame = NSRect(x: 26, y: 3, width: width - (todo.dueDate == nil ? 58 : 112), height: 20)
            label.font = .systemFont(ofSize: 13.5)
            label.lineBreakMode = .byTruncatingTail
            label.attributedStringValue = Self.attributedText(todo.text, completed: todo.isCompleted, tint: tint)
            addSubview(label)

            if let dueDate = todo.dueDate {
                dueLabel.frame = NSRect(x: width - 84, y: 4, width: 52, height: 18)
                dueLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
                dueLabel.alignment = .right
                dueLabel.stringValue = Self.dueText(dueDate)
                dueLabel.textColor = Self.dueColor(dueDate, tint: tint, completed: todo.isCompleted)
                dueLabel.toolTip = Self.dueTooltip(dueDate)
                addSubview(dueLabel)
            }

            deleteButton.frame = NSRect(x: width - 28, y: 5, width: 16, height: 16)
            deleteButton.isBordered = false
            deleteButton.image = NSImage(systemSymbolName: "minus.circle.fill", accessibilityDescription: "删除")?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 11, weight: .regular))
            deleteButton.contentTintColor = tint.withAlphaComponent(0.45)
            deleteButton.target = self
            deleteButton.action = #selector(deletePressed)
            deleteButton.isHidden = true
            addSubview(deleteButton)
        case .addNew:
            label.frame = NSRect(x: 6, y: 3, width: width - 12, height: 20)
            label.stringValue = "＋ 添加待办"
            label.font = .systemFont(ofSize: 13)
            label.textColor = tint.withAlphaComponent(0.45)
            addSubview(label)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func togglePressed() {
        onToggle?()
    }

    @objc private func deletePressed() {
        onDelete?()
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard case .todo = role else { return super.menu(for: event) }
        let menu = NSMenu()
        menu.autoenablesItems = false
        let entries: [(String, Selector)] = [
            ("今天", #selector(setDueToday)),
            ("明天", #selector(setDueTomorrow)),
            ("下周一", #selector(setDueNextMonday)),
            ("清除截止日期", #selector(clearDue))
        ]
        for (title, action) in entries {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        return menu
    }

    private var today: Date {
        Calendar.current.startOfDay(for: Date())
    }

    @objc private func setDueToday() {
        onSetDue?(today)
    }

    @objc private func setDueTomorrow() {
        onSetDue?(Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today)
    }

    @objc private func setDueNextMonday() {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: today)
        var offset = (2 - weekday + 7) % 7
        if offset == 0 { offset = 7 }
        onSetDue?(calendar.date(byAdding: .day, value: offset, to: today) ?? today)
    }

    @objc private func clearDue() {
        onSetDue?(nil)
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
        deleteButton.isHidden = false
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.05).cgColor
    }

    override func mouseExited(with event: NSEvent) {
        deleteButton.isHidden = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    private static let dueMonthDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M/d"
        return formatter
    }()

    private static func dueText(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "今天" }
        if calendar.isDateInTomorrow(date) { return "明天" }
        if calendar.isDateInYesterday(date) { return "昨天" }
        return dueMonthDayFormatter.string(from: date)
    }

    private static func dueTooltip(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateStyle = .medium
        return "截止 \(formatter.string(from: date))"
    }

    private static func dueColor(_ date: Date, tint: NSColor, completed: Bool) -> NSColor {
        if completed { return tint.withAlphaComponent(0.35) }
        let calendar = Calendar.current
        let dueDay = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: Date())
        if dueDay < today { return .systemRed }
        if dueDay == today { return .systemOrange }
        return tint.withAlphaComponent(0.5)
    }

    private static func attributedText(_ text: String, completed: Bool, tint: NSColor) -> NSAttributedString {
        let font = NSFont.systemFont(ofSize: 13.5)
        if completed {
            return NSAttributedString(string: text, attributes: [
                .foregroundColor: tint.withAlphaComponent(0.45),
                .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                .strikethroughColor: tint.withAlphaComponent(0.45),
                .font: font
            ])
        }
        return NSAttributedString(string: text, attributes: [
            .foregroundColor: tint,
            .font: font
        ])
    }
}

private final class TodoScrollIndicatorView: NSView {
    var tint: NSColor = .secondaryLabelColor {
        didSet { needsDisplay = true }
    }
    var onDrag: ((CGFloat) -> Void)?
    private var lastWindowY: CGFloat = 0
    private var isHighlighted = false {
        didSet { needsDisplay = true }
    }
    private var trackingArea: NSTrackingArea?

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0),
            xRadius: bounds.width / 2,
            yRadius: bounds.width / 2
        )
        tint.withAlphaComponent(isHighlighted ? 0.55 : 0.28).setFill()
        path.fill()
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
        isHighlighted = true
    }

    override func mouseExited(with event: NSEvent) {
        isHighlighted = false
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func mouseDown(with event: NSEvent) {
        lastWindowY = event.locationInWindow.y
    }

    override func mouseDragged(with event: NSEvent) {
        let y = event.locationInWindow.y
        let delta = y - lastWindowY
        lastWindowY = y
        onDrag?(delta)
    }
}

private final class TodoCheckboxButton: NSButton {
    var isCompleted = false {
        didSet { needsDisplay = true }
    }
    var tint: NSColor = .secondaryLabelColor {
        didSet { needsDisplay = true }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        bezelStyle = .regularSquare
        title = ""
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        let inset = bounds.insetBy(dx: 1.5, dy: 1.5)
        let circle = NSBezierPath(ovalIn: inset)
        circle.lineWidth = 1.4
        tint.withAlphaComponent(isCompleted ? 0.85 : 0.55).setStroke()
        circle.stroke()
        guard isCompleted else { return }
        let elbowY = isFlipped ? inset.maxY - 2.8 : inset.minY + 2.8
        let startY = inset.midY + (isFlipped ? 0.4 : -0.4)
        let endY = isFlipped ? inset.minY + 2.4 : inset.maxY - 2.4
        let check = NSBezierPath()
        check.move(to: NSPoint(x: inset.minX + 2.8, y: startY))
        check.line(to: NSPoint(x: inset.midX - 0.4, y: elbowY))
        check.line(to: NSPoint(x: inset.maxX - 2.2, y: endY))
        check.lineWidth = 1.6
        check.lineCapStyle = .round
        check.lineJoinStyle = .round
        tint.withAlphaComponent(0.9).setStroke()
        check.stroke()
    }
}

private final class TodoProgressView: NSView {
    var progress: CGFloat = 0 {
        didSet { needsDisplay = true }
    }
    var tint: NSColor = .secondaryLabelColor {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        let inset = bounds.insetBy(dx: 2, dy: 2)
        let track = NSBezierPath(ovalIn: inset)
        track.lineWidth = 2
        tint.withAlphaComponent(0.18).setStroke()
        track.stroke()
        guard progress > 0 else { return }
        let arc = NSBezierPath()
        arc.appendArc(
            withCenter: NSPoint(x: bounds.midX, y: bounds.midY),
            radius: inset.width / 2,
            startAngle: 90,
            endAngle: 90 - 360 * max(0, min(1, progress)),
            clockwise: true
        )
        arc.lineWidth = 2
        arc.lineCapStyle = .round
        tint.withAlphaComponent(0.85).setStroke()
        arc.stroke()
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private final class RecentFileRowView: NSView {
    static let rowHeight: CGFloat = 22

    let file: ShelfItem
    private let iconView = NSImageView()
    private let nameLabel = PassiveLabel(labelWithString: "")
    private var trackingArea: NSTrackingArea?

    init(file: ShelfItem, width: CGFloat) {
        self.file = file
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: Self.rowHeight))
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.backgroundColor = NSColor.clear.cgColor
        toolTip = file.path

        iconView.frame = NSRect(x: 4, y: (Self.rowHeight - 16) / 2, width: 16, height: 16)
        iconView.imageScaling = .scaleProportionallyUpOrDown
        if let url = file.url {
            iconView.image = NSWorkspace.shared.icon(forFile: url.path)
        }
        addSubview(iconView)

        nameLabel.frame = NSRect(x: 24, y: 2, width: max(20, width - 28), height: 18)
        nameLabel.font = .systemFont(ofSize: 12)
        nameLabel.textColor = AppearanceController.shared.titleColor.withAlphaComponent(0.82)
        nameLabel.lineBreakMode = .byTruncatingMiddle
        nameLabel.stringValue = file.title
        addSubview(nameLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.activeInKeyWindow, .mouseEnteredAndExited, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.055).cgColor
    }

    override func mouseExited(with event: NSEvent) {
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    func open() {
        guard let url = file.url else { return }
        NSWorkspace.shared.open(url)
    }

    func reveal() {
        guard let url = file.url else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func contextMenu() -> NSMenu {
        let menu = NSMenu()
        let openItem = NSMenuItem(title: "打开", action: #selector(openFromMenu), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)
        let revealItem = NSMenuItem(title: "在访达中显示", action: #selector(revealFromMenu), keyEquivalent: "")
        revealItem.target = self
        menu.addItem(revealItem)
        return menu
    }

    @objc private func openFromMenu() {
        open()
    }

    @objc private func revealFromMenu() {
        reveal()
    }
}

private final class PassiveLabel: NSTextField {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
