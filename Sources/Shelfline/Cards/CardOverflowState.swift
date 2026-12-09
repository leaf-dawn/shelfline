import CoreGraphics

/// 判断卡片是否超出可视区域，用于右边缘渐隐与“还有 N 张”提示。
enum CardOverflowState {
    struct Result: Equatable {
        /// 完全位于可视区域右侧之外、一张都看不到的卡片数量。
        let hiddenRight: Int
        /// 右侧仍有卡片未被完整看到（可能是部分露出，也可能完全隐藏）。
        let hasMoreRight: Bool
        /// 左侧仍有卡片被滚动到可视区域之外。
        let hasMoreLeft: Bool

        var isOverflowing: Bool { hiddenRight > 0 || hasMoreRight || hasMoreLeft }
    }

    static func evaluate(
        frames: [CGRect],
        visible: CGRect,
        tolerance: CGFloat = 1
    ) -> Result {
        guard !frames.isEmpty else {
            return Result(hiddenRight: 0, hasMoreRight: false, hasMoreLeft: false)
        }
        let hiddenRight = frames.filter { $0.minX >= visible.maxX - tolerance }.count
        let hasMoreRight = frames.contains { $0.maxX > visible.maxX + tolerance }
        let hasMoreLeft = frames.contains { $0.minX < visible.minX - tolerance }
        return Result(hiddenRight: hiddenRight, hasMoreRight: hasMoreRight, hasMoreLeft: hasMoreLeft)
    }
}
