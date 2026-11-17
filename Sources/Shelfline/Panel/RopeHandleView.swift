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

    override func draw(_ dirtyRect: NSRect) {
        let centerX = bounds.midX
        let knotY = bounds.minY + 10
        let cordAlpha: CGFloat = isHovered ? 0.82 : 0.5

        let cord = NSBezierPath()
        cord.move(to: NSPoint(x: centerX, y: bounds.maxY))
        cord.line(to: NSPoint(x: centerX, y: knotY + 4))
        cord.lineWidth = 2
        cord.lineCapStyle = .round

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.4)
        shadow.shadowBlurRadius = 2.5
        shadow.shadowOffset = NSSize(width: 0.8, height: -0.8)
        shadow.set()
        NSColor.white.withAlphaComponent(cordAlpha).setStroke()
        cord.stroke()
        NSGraphicsContext.restoreGraphicsState()

        let highlight = NSBezierPath()
        highlight.move(to: NSPoint(x: centerX + 0.6, y: bounds.maxY))
        highlight.line(to: NSPoint(x: centerX + 0.6, y: knotY + 5))
        highlight.lineWidth = 0.6
        NSColor.white.withAlphaComponent(cordAlpha * 0.6).setStroke()
        highlight.stroke()

        let wrap = NSBezierPath()
        wrap.move(to: NSPoint(x: centerX - 3.6, y: knotY + 15))
        wrap.line(to: NSPoint(x: centerX + 3.6, y: knotY + 12.6))
        wrap.lineWidth = 1.4
        wrap.lineCapStyle = .round
        NSColor.white.withAlphaComponent(cordAlpha * 0.8).setStroke()
        wrap.stroke()

        let knot = NSBezierPath(ovalIn: NSRect(x: centerX - 4.4, y: knotY - 4.4, width: 8.8, height: 8.8))
        knot.lineWidth = 1.9
        NSColor.white.withAlphaComponent(cordAlpha).setStroke()
        knot.stroke()
    }
}
