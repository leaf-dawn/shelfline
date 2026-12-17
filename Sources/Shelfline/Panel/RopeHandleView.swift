import AppKit

/// 一次绳子拖拽的位移：dx 向右为正，dy 向下为正。
struct RopePullDelta {
    var dx: CGFloat
    var dy: CGFloat
}

final class RopeHandleView: NSView {
    static let collapsedHeight: CGFloat = 52
    static let width: CGFloat = 44
    static let height: CGFloat = 44
    /// 收起状态下手柄圆心到面板顶边的距离，与卡片晾衣绳对齐。
    static let restOffsetFromTop: CGFloat = 38

    var onPullBegin: (() -> Void)?
    var onPullChanged: ((RopePullDelta) -> Void)?
    var onPullEnd: ((RopePullDelta) -> Void)?

    /// 手柄相对收起位置向下移动的距离，由面板控制器在拖动时驱动。
    var pullOffset: CGFloat = 0 {
        didSet {
            guard pullOffset != oldValue else { return }
            needsDisplay = true
        }
    }

    private var trackingArea: NSTrackingArea?
    private var pressStart: NSPoint?
    private var isTrackingPull = false
    private var isAttachedCursor = false
    private var isHovered = false {
        didSet {
            guard isHovered != oldValue else { return }
            needsDisplay = true
        }
    }
    private var isPressed = false {
        didSet {
            guard isPressed != oldValue else { return }
            needsDisplay = true
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    override func mouseDown(with event: NSEvent) {
        guard event.clickCount == 1 else { return }
        pressStart = screenPoint(of: event)
        isTrackingPull = true
        isPressed = true
        NSCursor.closedHand.push()
        isAttachedCursor = true
        onPullBegin?()
    }

    override func mouseDragged(with event: NSEvent) {
        guard isTrackingPull, let start = pressStart else { return }
        let point = screenPoint(of: event)
        onPullChanged?(RopePullDelta(dx: point.x - start.x, dy: max(0, start.y - point.y)))
    }

    override func mouseUp(with event: NSEvent) {
        guard isTrackingPull, let start = pressStart else { return }
        isTrackingPull = false
        pressStart = nil
        isPressed = false
        if isAttachedCursor {
            NSCursor.pop()
            isAttachedCursor = false
        }
        let end = screenPoint(of: event)
        onPullEnd?(RopePullDelta(dx: end.x - start.x, dy: max(0, start.y - end.y)))
    }

    /// 用事件自带的坐标换算屏幕坐标。`NSEvent.mouseLocation` 取的是物理光标，
    /// 和事件命中位置可能不一致（自动化点击、远程控制时尤其明显）。
    private func screenPoint(of event: NSEvent) -> NSPoint {
        guard let window = event.window ?? self.window else { return NSEvent.mouseLocation }
        return window.convertPoint(toScreen: event.locationInWindow)
    }

    override func draw(_ dirtyRect: NSRect) {
        // 透明窗口按实际绘制像素做命中测试，先用近乎不可见的填充撑满整块手柄，
        // 否则只有细线那几个像素能点中。
        NSColor.white.withAlphaComponent(0.004).setFill()
        NSBezierPath(rect: bounds).fill()

        let centerX = bounds.midX
        let topY = bounds.maxY
        let handleY = topY - Self.restOffsetFromTop - pullOffset
        let strength: CGFloat = isHovered || isPressed ? 1 : 0.92
        let pillWidth: CGFloat = isPressed ? 31 : (isHovered ? 29 : 26)
        let pillHeight: CGFloat = isPressed ? 11 : 9

        if isHovered || isPressed {
            let halo = NSRect(x: centerX - 21, y: handleY - 13, width: 42, height: 26)
            NSColor.white.withAlphaComponent(0.09).setFill()
            NSBezierPath(roundedRect: halo, xRadius: 13, yRadius: 13).fill()
        }

        // 绳子：深色外描边 + 白色芯线，浅色和深色壁纸下都能看清。
        NSGraphicsContext.saveGraphicsState()
        let cordShadow = NSShadow()
        cordShadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        cordShadow.shadowBlurRadius = 2.5
        cordShadow.shadowOffset = NSSize(width: 0, height: -1)
        cordShadow.set()
        let cordOutline = NSBezierPath()
        cordOutline.move(to: NSPoint(x: centerX, y: topY))
        cordOutline.line(to: NSPoint(x: centerX, y: handleY))
        cordOutline.lineWidth = 3.6
        cordOutline.lineCapStyle = .round
        NSColor.black.withAlphaComponent(0.22 * strength).setStroke()
        cordOutline.stroke()
        NSGraphicsContext.restoreGraphicsState()

        let cord = NSBezierPath()
        cord.move(to: NSPoint(x: centerX, y: topY))
        cord.line(to: NSPoint(x: centerX, y: handleY))
        cord.lineWidth = 1.5
        cord.lineCapStyle = .round
        NSColor.white.withAlphaComponent(0.92 * strength).setStroke()
        cord.stroke()

        // 抓手：横向小拉片，比圆结更像“可以往下拉”。
        let pillRect = NSRect(
            x: centerX - pillWidth / 2,
            y: handleY - pillHeight / 2,
            width: pillWidth,
            height: pillHeight
        )
        let pill = NSBezierPath(roundedRect: pillRect, xRadius: pillHeight / 2, yRadius: pillHeight / 2)
        pill.lineWidth = 1
        NSColor.white.withAlphaComponent(0.96 * strength).setFill()
        pill.fill()
        NSColor.black.withAlphaComponent(0.26 * strength).setStroke()
        pill.stroke()

        for offset in [-2.2, 2.2] {
            let grip = NSBezierPath()
            grip.move(to: NSPoint(x: centerX - 4.6, y: handleY + offset))
            grip.line(to: NSPoint(x: centerX + 4.6, y: handleY + offset))
            grip.lineWidth = 0.8
            NSColor.black.withAlphaComponent(0.16 * strength).setStroke()
            grip.stroke()
        }
    }
}
