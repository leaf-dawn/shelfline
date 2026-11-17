import Foundation

enum PanelGeometry {
    static func collapsedFrame(in visible: NSRect, width: CGFloat, height: CGFloat) -> NSRect {
        NSRect(x: visible.midX - width / 2, y: visible.maxY - height, width: width, height: height)
    }

    static func expandedFrame(height: CGFloat, in visible: NSRect) -> NSRect {
        NSRect(x: visible.minX, y: visible.maxY - height, width: visible.width, height: height)
    }
}

enum PanelVisibilityPolicy {
    static let hideDelay: TimeInterval = 0.85

    static func shouldHide(
        isVisible: Bool,
        keepsVisible: Bool,
        isDragging: Bool,
        isPointerInside: Bool,
        elapsed: TimeInterval
    ) -> Bool {
        isVisible && !keepsVisible && !isDragging && !isPointerInside && elapsed > hideDelay
    }

    static func shouldReveal(isVisible: Bool, isPaused: Bool, isPointerAtTopEdge: Bool) -> Bool {
        !isVisible && !isPaused && isPointerAtTopEdge
    }
}
