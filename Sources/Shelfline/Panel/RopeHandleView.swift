import AppKit

final class RopeHandleView: NSView {
    static let collapsedHeight: CGFloat = 52
    static let width: CGFloat = 44
    static let height: CGFloat = 44

    var onPullBegin: (() -> Void)?
    var onPullEnd: (() -> Void)?

    private var trackingArea: NSTrackingArea?
    private var isTrackingPull = false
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
        addCursorRect(bounds, cursor: .pointingHand)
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
        isTrackingPull = true
        isPressed = true
        onPullBegin?()
    }

    override func mouseUp(with event: NSEvent) {
        guard isTrackingPull else { return }
        isTrackingPull = false
        isPressed = false
        onPullEnd?()
    }

    override func draw(_ dirtyRect: NSRect) {
        // 透明窗口按实际绘制像素做命中测试，先用近乎不可见的填充撑满整块手柄，
        // 否则只有细线那几个像素能点中。
        NSColor.white.withAlphaComponent(0.004).setFill()
        NSBezierPath(rect: bounds).fill()

        // 深色描边 + 白色芯线：浅色壁纸和深色壁纸下都能看清。
        let centerX = bounds.midX
        let knotY = bounds.minY + 11
        let strength: CGFloat = isHovered ? 1 : 0.86
        let knotRadius: CGFloat = isPressed ? 6 : 5.2
        let outlineColor = NSColor.black.withAlphaComponent(0.3 * strength)
        let cordColor = NSColor.white.withAlphaComponent(0.94 * strength)

        let outline = NSBezierPath()
        outline.move(to: NSPoint(x: centerX, y: bounds.maxY))
        outline.line(to: NSPoint(x: centerX, y: knotY))
        outline.lineWidth = 4
        outline.lineCapStyle = .round
        outlineColor.setStroke()
        outline.stroke()

        let cord = NSBezierPath()
        cord.move(to: NSPoint(x: centerX, y: bounds.maxY))
        cord.line(to: NSPoint(x: centerX, y: knotY))
        cord.lineWidth = 1.7
        cord.lineCapStyle = .round
        cordColor.setStroke()
        cord.stroke()

        let knotRect = NSRect(
            x: centerX - knotRadius,
            y: knotY - knotRadius,
            width: knotRadius * 2,
            height: knotRadius * 2
        )
        let knotOutline = NSBezierPath(ovalIn: knotRect.insetBy(dx: -0.8, dy: -0.8))
        knotOutline.lineWidth = 3.4
        outlineColor.setStroke()
        knotOutline.stroke()

        let knot = NSBezierPath(ovalIn: knotRect)
        knot.lineWidth = 1.7
        cordColor.setStroke()
        knot.stroke()

        let wrapOutline = NSBezierPath()
        wrapOutline.move(to: NSPoint(x: centerX - 4.4, y: knotY + 18))
        wrapOutline.line(to: NSPoint(x: centerX + 4.4, y: knotY + 15.4))
        wrapOutline.lineWidth = 3
        wrapOutline.lineCapStyle = .round
        outlineColor.setStroke()
        wrapOutline.stroke()

        let wrap = NSBezierPath()
        wrap.move(to: NSPoint(x: centerX - 4.4, y: knotY + 18))
        wrap.line(to: NSPoint(x: centerX + 4.4, y: knotY + 15.4))
        wrap.lineWidth = 1.3
        wrap.lineCapStyle = .round
        cordColor.setStroke()
        wrap.stroke()
    }
}
