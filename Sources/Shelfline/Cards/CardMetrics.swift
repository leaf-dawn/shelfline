import AppKit

enum CardMetrics {
    static let width: CGFloat = 150
    static let height: CGFloat = 166
    static let halfWidth = width / 2
    static let y: CGFloat = 4

    static let size = NSSize(width: width, height: height)
    static let wideWidth: CGFloat = 220
    static let noteHeight: CGFloat = 243
    static let noteSize = NSSize(width: wideWidth, height: noteHeight)
    static let todoSize = NSSize(width: wideWidth, height: height)
    static let edgeMargin: CGFloat = 116
    static let ropeY: CGFloat = 182
    static let paperclipFrame = NSRect(x: 61, y: 130, width: 28, height: 64)

    static let panelHeight: CGFloat = 220
    static let ropeOffsetFromTop: CGFloat = 38
    static let cardTopOffsetFromTop: CGFloat = 50
    static let cardBottomPadding: CGFloat = 4

    static func size(for kind: ShelfItemKind) -> NSSize {
        switch kind {
        case .todo: return todoSize
        case .note: return noteSize
        default: return size
        }
    }

    static func paperclipFrame(for size: NSSize) -> NSRect {
        NSRect(x: (size.width - 28) / 2, y: size.height - 36, width: 28, height: 64)
    }

    static func ropeY(for panelHeight: CGFloat) -> CGFloat {
        panelHeight - ropeOffsetFromTop
    }

    static func cardY(for panelHeight: CGFloat, cardHeight: CGFloat = height) -> CGFloat {
        panelHeight - cardTopOffsetFromTop - cardHeight
    }

    static func panelHeight(forCardHeight cardHeight: CGFloat) -> CGFloat {
        max(panelHeight, cardTopOffsetFromTop + cardHeight + cardBottomPadding)
    }
}
