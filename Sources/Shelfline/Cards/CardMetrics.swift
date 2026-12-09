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
    static let todoMaxHeight: CGFloat = 344
    static let todoHeaderHeight: CGFloat = 46
    static let todoBottomInset: CGFloat = 10
    static let todoRowHeight: CGFloat = 26
    static let recentSize = NSSize(width: wideWidth, height: 200)
    static let linkSize = NSSize(width: wideWidth, height: height)
    static let edgeMargin: CGFloat = 116
    /// 归一化坐标参照的设计画布宽度；所有归一化换算共用它，避免各处写死不同数值。
    static let designCanvasWidth: CGFloat = 2400
    static let ropeY: CGFloat = 182
    static let paperclipFrame = NSRect(x: 61, y: 130, width: 28, height: 64)

    static let panelHeight: CGFloat = 220
    static let ropeOffsetFromTop: CGFloat = 38
    static let cardTopOffsetFromTop: CGFloat = 50
    static let cardBottomPadding: CGFloat = 4

    static let noteMinHeight: CGFloat = noteHeight
    static let noteMaxHeight: CGFloat = 460
    static let noteTextInset: CGFloat = 16
    /// 顶部留给回形针，底部留给悬停操作条。
    static let noteTextTopInset: CGFloat = 52
    static let noteTextBottomInset: CGFloat = 26

    static func size(for kind: ShelfItemKind) -> NSSize {
        switch kind {
        case .todo: return todoSize
        case .note: return noteSize
        case .recentFiles: return recentSize
        case .link: return linkSize
        default: return size
        }
    }

    static func size(for item: ShelfItem) -> NSSize {
        if item.kind == .todo {
            return NSSize(width: wideWidth, height: todoHeight(for: item.todos?.count ?? 0))
        }
        guard item.kind == .note else { return size(for: item.kind) }
        return NSSize(width: wideWidth, height: noteHeight(for: item.text ?? ""))
    }

    /// 待办卡随条目数增高；3 条以内维持默认高度，超出后每条 +26pt，到上限后改为列表内滚动。
    static func todoHeight(for count: Int) -> CGFloat {
        let content = todoHeaderHeight + CGFloat(count + 1) * todoRowHeight + todoBottomInset
        return min(todoMaxHeight, max(height, content))
    }

    static func noteHeight(for text: String) -> CGFloat {
        guard !text.isEmpty else { return noteMinHeight }
        let width = wideWidth - noteTextInset * 2
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        let attributes: [NSAttributedString.Key: Any] = [
            .font: DesignTokens.Typography.cardBody,
            .paragraphStyle: paragraph
        ]
        let measured = (text as NSString).boundingRect(
            with: NSSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes
        ).height
        let height = ceil(measured) + noteTextTopInset + noteTextBottomInset
        return min(noteMaxHeight, max(noteMinHeight, height))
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
