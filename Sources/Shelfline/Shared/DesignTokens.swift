import AppKit

enum DesignTokens {
    enum Radius {
        static let card: CGFloat = 16
        static let panel: CGFloat = 14
        static let control: CGFloat = 8
        static let chip: CGFloat = 6
        static let actionBar: CGFloat = 12
    }

    enum Spacing {
        static let cardInset: CGFloat = 14
        static let rowGap: CGFloat = 6
        static let chipGap: CGFloat = 4
        static let cardGap: CGFloat = 16
    }

    enum Typography {
        static let cardTitle = NSFont.systemFont(ofSize: 14, weight: .semibold)
        static let cardBody = NSFont.systemFont(ofSize: 13.5)
        static let cardMeta = NSFont.systemFont(ofSize: 11, weight: .medium)
        static let editorBody = NSFont.systemFont(ofSize: 15)
        static let actionIcon: CGFloat = 11
        static let actionWeight = NSFont.Weight.medium
    }

    enum Motion {
        static let hover: TimeInterval = 0.2
        static let press: TimeInterval = 0.12
        static let appear: TimeInterval = 0.3
        static let actionBarFade: TimeInterval = 0.16
    }

    enum Control {
        static let hoverScale: CGFloat = 1.035
        static let pressedScale: CGFloat = 0.97
        static let actionBarHeight: CGFloat = 24
        static let actionButtonSize: CGFloat = 20
        static let actionBarBottomInset: CGFloat = 4
        static let actionBarButtonGap: CGFloat = 2
    }

    static let actionBarIcons = ["square.and.pencil", "bell", "archivebox", "ellipsis"]
}
