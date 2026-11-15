import AppKit

struct CommandPaletteCommand {
    let title: String
    let subtitle: String
    let symbolName: String
    let shortcut: String?
    let perform: () -> Void

    init(
        title: String,
        subtitle: String = "",
        symbolName: String = "command",
        shortcut: String? = nil,
        perform: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.symbolName = symbolName
        self.shortcut = shortcut
        self.perform = perform
    }
}

enum CommandPaletteFilter {
    static func filter(_ commands: [CommandPaletteCommand], query: String) -> [CommandPaletteCommand] {
        let tokens = query.lowercased().split(whereSeparator: { $0.isWhitespace })
        guard !tokens.isEmpty else { return commands }
        return commands.filter { command in
            let haystack = "\(command.title) \(command.subtitle)".lowercased()
            return tokens.allSatisfy { haystack.contains($0) }
        }
    }
}

final class CommandPaletteController: NSObject, NSTextFieldDelegate, NSWindowDelegate {
    private static let panelSize = NSSize(width: 600, height: 448)
    private static let rowHeight: CGFloat = 52
    private static let rowGap: CGFloat = 4

    private let panel: KeyablePanel
    private let background = NSVisualEffectView()
    private let field = NSTextField()
    private let searchIcon = NSImageView()
    private let topDivider = NSView()
    private let scrollView = NSScrollView()
    private let document = FlippedDocumentView()
    private let footerDivider = NSView()
    private let footerLabel = NSTextField(labelWithString: "↑↓ 选择    ↵ 执行    esc 关闭")
    private let emptyLabel = NSTextField(labelWithString: "没有匹配的命令")
    private let countLabel = NSTextField(labelWithString: "")

    private let commands: [CommandPaletteCommand]
    private var visibleCommands: [CommandPaletteCommand] = []
    private var rows: [CommandPaletteRowView] = []
    private var selectedIndex = 0

    init(commands: [CommandPaletteCommand]) {
        self.commands = commands
        panel = KeyablePanel(
            contentRect: NSRect(origin: .zero, size: Self.panelSize),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        super.init()
        configurePanel()
        configureContent()
        refresh()
    }

    var isVisible: Bool { panel.isVisible }

    func show(query: String = "") {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        field.stringValue = query
        refresh()
        let height = panel.frame.height
        let target = NSPoint(
            x: visible.midX - Self.panelSize.width / 2,
            y: visible.maxY - height - 150
        )
        scrollToSelection()
        panel.setFrameOrigin(NSPoint(x: target.x, y: target.y + 10))
        panel.alphaValue = 0
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.85, 0.25, 1)
            panel.animator().setFrameOrigin(target)
            panel.animator().alphaValue = 1
        }
    }

    func hide() {
        field.stringValue = ""
        panel.orderOut(nil)
        panel.alphaValue = 1
    }

    func next() {
        guard !visibleCommands.isEmpty else { return }
        select(index: (selectedIndex + 1) % visibleCommands.count)
    }

    func previous() {
        guard !visibleCommands.isEmpty else { return }
        select(index: (selectedIndex - 1 + visibleCommands.count) % visibleCommands.count)
    }

    func executeSelected() {
        guard visibleCommands.indices.contains(selectedIndex) else { return }
        let command = visibleCommands[selectedIndex]
        hide()
        DispatchQueue.main.async {
            command.perform()
        }
    }

    func savePreview(to url: URL) {
        let view = panel.contentView
        guard let view, let representation = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: representation)
        guard let data = representation.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: url)
    }

    // MARK: - Configuration

    private func configurePanel() {
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isReleasedWhenClosed = false
        panel.delegate = self
    }

    private func configureContent() {
        background.frame = NSRect(origin: .zero, size: Self.panelSize)
        background.autoresizingMask = [.width, .height]
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 16
        background.layer?.cornerCurve = .continuous
        background.layer?.masksToBounds = true
        background.layer?.borderWidth = 1
        background.layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor

        searchIcon.image = NSImage(
            systemSymbolName: "magnifyingglass",
            accessibilityDescription: "搜索命令"
        )
        searchIcon.contentTintColor = .secondaryLabelColor
        background.addSubview(searchIcon)

        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = NSFont.systemFont(ofSize: 16, weight: .regular)
        field.placeholderString = "搜索命令：便签、导出、主题、内容库…"
        field.delegate = self
        background.addSubview(field)

        topDivider.wantsLayer = true
        topDivider.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
        background.addSubview(topDivider)

        footerDivider.wantsLayer = true
        footerDivider.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
        background.addSubview(footerDivider)

        footerLabel.font = DesignTokens.Typography.cardMeta
        footerLabel.textColor = .secondaryLabelColor
        background.addSubview(footerLabel)

        countLabel.font = DesignTokens.Typography.cardMeta
        countLabel.textColor = .secondaryLabelColor
        countLabel.alignment = .right
        background.addSubview(countLabel)

        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = document
        background.addSubview(scrollView)

        emptyLabel.font = DesignTokens.Typography.cardBody
        emptyLabel.textColor = .tertiaryLabelColor
        emptyLabel.alignment = .center
        emptyLabel.isHidden = true
        document.addSubview(emptyLabel)

        panel.contentView = background
        layoutContent()
    }

    private func layoutContent() {
        let size = background.bounds.size
        searchIcon.frame = NSRect(x: 20, y: size.height - 41, width: 20, height: 20)
        field.frame = NSRect(x: 48, y: size.height - 47, width: size.width - 68, height: 32)
        topDivider.frame = NSRect(x: 0, y: size.height - 60, width: size.width, height: 1)
        footerDivider.frame = NSRect(x: 0, y: 35, width: size.width, height: 1)
        footerLabel.frame = NSRect(x: 20, y: 9, width: 320, height: 18)
        countLabel.frame = NSRect(x: size.width - 140, y: 9, width: 120, height: 18)
        scrollView.frame = NSRect(x: 8, y: 40, width: size.width - 16, height: max(40, size.height - 104))
    }

    private func desiredPanelHeight() -> CGFloat {
        guard !visibleCommands.isEmpty else { return 200 }
        let visibleRows = min(visibleCommands.count, 7)
        return 116 + CGFloat(visibleRows) * (Self.rowHeight + Self.rowGap)
    }

    private func applyPanelHeight(_ height: CGFloat) {
        guard panel.frame.height != height else { return }
        let top = panel.frame.maxY
        panel.setFrame(
            NSRect(x: panel.frame.minX, y: top - height, width: Self.panelSize.width, height: height),
            display: true
        )
        background.frame = NSRect(origin: .zero, size: NSSize(width: Self.panelSize.width, height: height))
        layoutContent()
    }

    // MARK: - Results

    private func refresh() {
        visibleCommands = CommandPaletteFilter.filter(commands, query: field.stringValue)
        selectedIndex = visibleCommands.isEmpty ? 0 : min(selectedIndex, visibleCommands.count - 1)
        countLabel.stringValue = visibleCommands.isEmpty ? "" : "\(visibleCommands.count) 个命令"
        emptyLabel.isHidden = !visibleCommands.isEmpty
        applyPanelHeight(desiredPanelHeight())

        rows.forEach { $0.removeFromSuperview() }
        rows = visibleCommands.map { command in
            let row = CommandPaletteRowView(command: command)
            row.onActivate = { [weak self] in
                guard let self, let index = self.rows.firstIndex(of: row) else { return }
                self.selectedIndex = index
                self.executeSelected()
            }
            row.onHover = { [weak self] in
                guard let self, let index = self.rows.firstIndex(of: row), index != self.selectedIndex else { return }
                self.select(index: index, scroll: false)
            }
            document.addSubview(row)
            return row
        }
        layoutRows()
        updateSelectionHighlight()
    }

    private func layoutRows() {
        let width = scrollView.frame.width - 8
        for (index, row) in rows.enumerated() {
            row.frame = NSRect(
                x: 4,
                y: 6 + CGFloat(index) * (Self.rowHeight + Self.rowGap),
                width: width,
                height: Self.rowHeight
            )
        }
        let contentHeight = 12 + CGFloat(rows.count) * (Self.rowHeight + Self.rowGap)
        document.frame = NSRect(
            x: 0,
            y: 0,
            width: scrollView.frame.width,
            height: max(contentHeight, scrollView.frame.height)
        )
        scrollView.hasVerticalScroller = contentHeight > scrollView.frame.height + 0.5
        emptyLabel.frame = NSRect(x: 0, y: document.frame.height / 2 - 10, width: document.frame.width, height: 20)
    }

    private func select(index: Int, scroll: Bool = true) {
        guard visibleCommands.indices.contains(index) else { return }
        selectedIndex = index
        updateSelectionHighlight()
        if scroll { scrollToSelection() }
    }

    private func updateSelectionHighlight() {
        for (index, row) in rows.enumerated() {
            row.setSelected(index == selectedIndex)
        }
    }

    private func scrollToSelection() {
        guard rows.indices.contains(selectedIndex) else { return }
        document.scrollToVisible(rows[selectedIndex].frame.insetBy(dx: 0, dy: -6))
    }

    // MARK: - NSTextFieldDelegate

    func controlTextDidChange(_ obj: Notification) {
        selectedIndex = 0
        refresh()
        scrollToSelection()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.moveUp(_:)):
            previous()
            return true
        case #selector(NSResponder.moveDown(_:)):
            next()
            return true
        case #selector(NSResponder.insertNewline(_:)):
            executeSelected()
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            hide()
            return true
        default:
            return false
        }
    }

    // MARK: - NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) {
        guard panel.isVisible else { return }
        hide()
    }
}

private final class FlippedDocumentView: NSView {
    override var isFlipped: Bool { true }
}

private final class CommandPaletteRowView: NSView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let iconView = NSImageView()
    private let iconBackground = NSView()
    private let shortcutLabel = NSTextField(labelWithString: "")
    private var trackingArea: NSTrackingArea?

    var onActivate: (() -> Void)?
    var onHover: (() -> Void)?

    init(command: CommandPaletteCommand) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = NSColor.clear.cgColor

        iconBackground.frame = NSRect(x: 10, y: 12, width: 28, height: 28)
        iconBackground.wantsLayer = true
        iconBackground.layer?.cornerRadius = 8
        iconBackground.layer?.cornerCurve = .continuous
        iconBackground.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.12).cgColor
        addSubview(iconBackground)

        iconView.frame = NSRect(x: 16, y: 18, width: 16, height: 16)
        iconView.image = NSImage(
            systemSymbolName: command.symbolName,
            accessibilityDescription: command.title
        )
        iconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        iconView.contentTintColor = .controlAccentColor
        addSubview(iconView)

        titleLabel.stringValue = command.title
        titleLabel.font = NSFont.systemFont(ofSize: 13.5, weight: .medium)
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.frame = NSRect(x: 50, y: 27, width: 400, height: 17)
        addSubview(titleLabel)

        subtitleLabel.stringValue = command.subtitle
        subtitleLabel.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.isHidden = command.subtitle.isEmpty
        subtitleLabel.frame = NSRect(x: 50, y: 9, width: 400, height: 15)
        addSubview(subtitleLabel)

        if let shortcut = command.shortcut, !shortcut.isEmpty {
            shortcutLabel.stringValue = shortcut
            shortcutLabel.font = NSFont.monospacedSystemFont(ofSize: 10.5, weight: .medium)
            shortcutLabel.textColor = .secondaryLabelColor
            shortcutLabel.alignment = .center
            shortcutLabel.wantsLayer = true
            shortcutLabel.layer?.cornerRadius = 5
            shortcutLabel.layer?.cornerCurve = .continuous
            shortcutLabel.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
            addSubview(shortcutLabel)
        }
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layout() {
        super.layout()
        let width = bounds.width
        let titleWidth = width - 50 - (shortcutLabel.superview == nil ? 12 : 74)
        titleLabel.frame = NSRect(x: 50, y: 27, width: max(60, titleWidth), height: 17)
        subtitleLabel.frame = NSRect(x: 50, y: 9, width: max(60, titleWidth), height: 15)
        let badgeWidth = (shortcutLabel.stringValue as NSString)
            .size(withAttributes: [.font: shortcutLabel.font as Any]).width + 12
        shortcutLabel.frame = NSRect(x: width - badgeWidth - 12, y: 18, width: badgeWidth, height: 17)
    }

    func setSelected(_ selected: Bool) {
        layer?.backgroundColor = selected
            ? NSColor.controlAccentColor.withAlphaComponent(0.14).cgColor
            : NSColor.clear.cgColor
        layer?.borderWidth = selected ? 1 : 0
        layer?.borderColor = selected
            ? NSColor.controlAccentColor.withAlphaComponent(0.28).cgColor
            : NSColor.clear.cgColor
        iconBackground.layer?.backgroundColor = selected
            ? NSColor.controlAccentColor.withAlphaComponent(0.2).cgColor
            : NSColor.controlAccentColor.withAlphaComponent(0.12).cgColor
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        onHover?()
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }
}
