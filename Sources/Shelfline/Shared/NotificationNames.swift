import Foundation

extension Notification.Name {
    static let shelflineStoreDidChange = Notification.Name("ShelflineStoreDidChange")
    static let shelflineCardDragDidBegin = Notification.Name("ShelflineCardDragDidBegin")
    static let shelflineCardDragDidEnd = Notification.Name("ShelflineCardDragDidEnd")
    static let shelflineCardReorderDidBegin = Notification.Name("ShelflineCardReorderDidBegin")
    static let shelflineCardReorderDidEnd = Notification.Name("ShelflineCardReorderDidEnd")
    static let shelflineCardHoverDidChange = Notification.Name("ShelflineCardHoverDidChange")
    static let shelflineAppearanceDidChange = Notification.Name("ShelflineAppearanceDidChange")
    static let shelflineCardEditingDidBegin = Notification.Name("ShelflineCardEditingDidBegin")
    static let shelflineCardEditingDidEnd = Notification.Name("ShelflineCardEditingDidEnd")
    static let shelflineItemDidRemove = Notification.Name("ShelflineItemDidRemove")
    static let shelflineUndoAvailabilityDidChange = Notification.Name("ShelflineUndoAvailabilityDidChange")
}
