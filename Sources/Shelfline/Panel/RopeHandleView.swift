import AppKit

final class RopeHandleView: NSView {
    static let collapsedHeight: CGFloat = 52
    static let width: CGFloat = 44
    static let height: CGFloat = 44

    var onPullBegin: (() -> Void)?
    var onPull: ((CGFloat) -> Void)?
    var onPullEnd: ((CGFloat) -> Void)?
    var onDoubleClick: (() -> Void)?

    private var dragStartY: CGFloat = 0
    private var trackingArea: NSTrackingArea?
    private var isHovered = false {
        didSet {
            guard isHovered != oldValue else { return }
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
        addCursorRect(bounds, cursor: .resizeUpDown)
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
        if event.clickCount == 2 {
            onDoubleClick?()
            return
        }
        dragStartY = NSEvent.mouseLocation.y
        onPullBegin?()
    }

    override func mouseDragged(with event: NSEvent) {
        onPull?(dragStartY - NSEvent.mouseLocation.y)
    }

    override func mouseUp(with event: NSEvent) {
        onPullEnd?(dragStartY - NSEvent.mouseLocation.y)
    }

    static func pulledHeight(base: CGFloat, translation: CGFloat, minimum: CGFloat, maximum: CGFloat) -> CGFloat {
        min(maximum, max(minimum, base + translation))
    }

    /// 面板贴着屏幕顶边，向上可拖的距离很小，所以「往上顶一下」就算收起意图。
    static func shouldCollapse(height: CGFloat, translation: CGFloat, minimum: CGFloat) -> Bool {
        if translation <= -16 { return true }
        return height < minimum + 48
    }

    override func draw(_ dirtyRect: NSRect) {
        // 深色描边 + 白色芯线：浅色壁纸和深色壁纸下都能看清。
        let centerX = bounds.midX
        let knotY = bounds.minY + 11
        let strength: CGFloat = isHovered ? 1 : 0.86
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

        let knotRect = NSRect(x: centerX - 5.2, y: knotY - 5.2, width: 10.4, height: 10.4)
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
