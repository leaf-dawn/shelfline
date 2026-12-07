import CoreGraphics
import Foundation

/// 卡片横向布局的纯逻辑：保证任意两张卡片之间至少留出 `gap`，
/// 并在拖拽时把相邻卡片像实体一样推开。所有结果只依赖输入，不保存状态，
/// 因此动画中途被打断也能直接重算。
enum CardLayoutEngine {
    struct Box: Equatable {
        let id: UUID
        let width: CGFloat
        var center: CGFloat

        var halfWidth: CGFloat { width / 2 }

        init(id: UUID, width: CGFloat, center: CGFloat) {
            self.id = id
            self.width = width
            self.center = center
        }
    }

    struct DragLayout: Equatable {
        var activeCenter: CGFloat
        var positions: [UUID: CGFloat]
    }

    /// 一整排卡片无重叠排列所需的最小宽度。
    static func requiredWidth(_ boxes: [Box], gap: CGFloat) -> CGFloat {
        guard !boxes.isEmpty else { return 0 }
        let widths = boxes.reduce(CGFloat.zero) { $0 + $1.width }
        return widths + gap * CGFloat(boxes.count - 1)
    }

    /// 松手/加载时的整理结果：保持相对顺序，只消除重叠。
    static func settled(
        _ boxes: [Box],
        within range: ClosedRange<CGFloat>,
        gap: CGFloat
    ) -> [UUID: CGFloat] {
        let sorted = boxes.sorted(by: order)
        guard !sorted.isEmpty else { return [:] }
        if sorted.count == 1 {
            return [sorted[0].id: clamped(sorted[0].center, within: range)]
        }

        let lower = range.lowerBound
        let upper = max(range.lowerBound, range.upperBound)
        var centers = sorted.map(\.center)

        for index in 1..<sorted.count {
            let minimum = centers[index - 1] + sorted[index - 1].halfWidth + gap + sorted[index].halfWidth
            centers[index] = max(centers[index], minimum)
        }

        if centers[0] < lower {
            let delta = lower - centers[0]
            for index in centers.indices { centers[index] += delta }
        }

        if centers[centers.count - 1] > upper {
            let delta = centers[centers.count - 1] - upper
            for index in centers.indices { centers[index] -= delta }

            if centers[0] < lower {
                var running = lower + sorted[0].halfWidth
                centers[0] = running
                for index in 1..<sorted.count {
                    running += sorted[index - 1].halfWidth + gap + sorted[index].halfWidth
                    centers[index] = running
                }
            }
        }

        var positions: [UUID: CGFloat] = [:]
        for (index, box) in sorted.enumerated() {
            positions[box.id] = centers[index]
        }
        return positions
    }

    /// 拖拽中的联动结果：活动卡片停在 `activeCenter`，其余卡片按侧别被推开。
    /// 传入的 `boxes` 使用各卡片当前存储的中心，活动卡片会被 `activeCenter` 覆盖。
    static func dragging(
        _ boxes: [Box],
        activeID: UUID,
        activeCenter: CGFloat,
        within range: ClosedRange<CGFloat>,
        gap: CGFloat
    ) -> DragLayout {
        guard let active = boxes.first(where: { $0.id == activeID }) else {
            return DragLayout(activeCenter: range.lowerBound, positions: [:])
        }

        let lower = range.lowerBound
        let upper = max(lower, range.upperBound)
        var center = clamped(activeCenter, within: lower...upper)
        let others = boxes.filter { $0.id != activeID }
        var positions: [UUID: CGFloat] = [:]

        guard !others.isEmpty else {
            positions[activeID] = center
            return DragLayout(activeCenter: center, positions: positions)
        }

        for _ in 0..<4 {
            let left = others.filter { $0.center < center }.sorted(by: order)
            let right = others.filter { $0.center >= center }.sorted(by: order)

            var anchor = center + active.halfWidth + gap
            for box in right {
                let pushed = max(box.center, anchor + box.halfWidth)
                positions[box.id] = pushed
                anchor = pushed + box.halfWidth + gap
            }

            anchor = center - active.halfWidth - gap
            for box in left.reversed() {
                let pushed = min(box.center, anchor - box.halfWidth)
                positions[box.id] = pushed
                anchor = pushed - box.halfWidth - gap
            }

            var shift: CGFloat = 0
            if let leftMost = left.first,
               let pushed = positions[leftMost.id],
               pushed < lower {
                shift = lower - pushed
            } else if let rightMost = right.last,
                      let pushed = positions[rightMost.id],
                      pushed > upper {
                shift = upper - pushed
            }

            if abs(shift) < 0.5 { break }
            let adjusted = clamped(center + shift, within: lower...upper)
            if abs(adjusted - center) < 0.5 { break }
            center = adjusted
        }

        positions[activeID] = center
        return DragLayout(activeCenter: center, positions: positions)
    }

    private static func order(_ lhs: Box, _ rhs: Box) -> Bool {
        if lhs.center == rhs.center { return lhs.id.uuidString < rhs.id.uuidString }
        return lhs.center < rhs.center
    }

    private static func clamped(_ value: CGFloat, within range: ClosedRange<CGFloat>) -> CGFloat {
        min(range.upperBound, max(range.lowerBound, value))
    }
}
