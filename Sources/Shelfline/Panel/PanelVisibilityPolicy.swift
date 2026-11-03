import Foundation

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
