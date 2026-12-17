import CoreGraphics

/// 下拉绳子时的距离换算，保持纯函数以便测试。
enum PullMetrics {
    /// 位移不超过这个值视为“轻点”，仍然切换展开/收起。
    static let clickTolerance: CGFloat = 3
    /// 松手时超过这个距离就展开，否则弹回收起。
    static let expandThreshold: CGFloat = 52
    /// 从这个距离开始让卡片显形。
    static let revealStart: CGFloat = 28
    /// 到这个距离时内容完全不透明；之后再拉只增加面板高度。
    static let revealFull: CGFloat = 150

    static func isClick(_ distance: CGFloat) -> Bool {
        distance < clickTolerance
    }

    /// 横向也几乎没动才算轻点；只横向拖动属于“挪位置”，不能触发展开。
    static func isTap(dx: CGFloat, dy: CGFloat) -> Bool {
        abs(dx) < clickTolerance && dy < clickTolerance
    }

    /// 垂直位移超过这个值才进入“下拉展开”模式，之前保持收起条随手左右移动。
    static let verticalDeadzone: CGFloat = 4

    /// 把收起条中心的水平偏移钳制在屏幕范围内，留一点边距。
    static func clampOffsetX(_ offset: CGFloat, visibleWidth: CGFloat, tabWidth: CGFloat, margin: CGFloat = 8) -> CGFloat {
        let maxOffset = visibleWidth / 2 - tabWidth / 2 - margin
        return min(max(offset, -maxOffset), maxOffset)
    }

    static func shouldExpand(_ distance: CGFloat) -> Bool {
        distance >= expandThreshold
    }

    /// 拖动过程中面板内容的透明度：先保持空白，再平滑显形。
    static func revealAlpha(for distance: CGFloat) -> CGFloat {
        guard distance > revealStart else { return 0 }
        guard distance < revealFull else { return 1 }
        let t = (distance - revealStart) / (revealFull - revealStart)
        return t * t * (3 - 2 * t)
    }

    /// 拖动时面板高度：跟手 1:1，超过内容高度后进入阻尼区。
    static func panelHeight(collapsedHeight: CGFloat, contentHeight: CGFloat, distance: CGFloat) -> CGFloat {
        let total = max(0, contentHeight - collapsedHeight)
        guard distance > total else { return collapsedHeight + distance }
        let overshoot = distance - total
        return collapsedHeight + total + overshoot * 0.22
    }

    /// 手柄该移动的距离：跟手，但在内容高度处停住，避免拉出屏幕。
    static func handleOffset(contentHeight: CGFloat, collapsedHeight: CGFloat, distance: CGFloat) -> CGFloat {
        let total = max(0, contentHeight - collapsedHeight)
        return min(distance, total)
    }
}
