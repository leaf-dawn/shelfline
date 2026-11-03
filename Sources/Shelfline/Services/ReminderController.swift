import AppKit
import UserNotifications

final class ReminderController: NSObject, UNUserNotificationCenterDelegate {
    var onReveal: ((ShelfItem.ID) -> Void)?

    private let store: ShelfStore
    private let center = UNUserNotificationCenter.current()
    private var scheduledDates: [ShelfItem.ID: Date] = [:]

    init(store: ShelfStore) {
        self.store = store
        super.init()
        center.delegate = self
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func start() {
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        sync()
        NotificationCenter.default.addObserver(self, selector: #selector(sync), name: .shelflineStoreDidChange, object: nil)
    }

    @objc private func sync() {
        let reminders = Dictionary(uniqueKeysWithValues: store.items.compactMap { item in
            item.reminderAt.map { (item.id, $0) }
        })
        let removed = scheduledDates.keys.filter { reminders[$0] == nil }
        if !removed.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: removed.map(\.uuidString))
            removed.forEach { scheduledDates.removeValue(forKey: $0) }
        }
        for (id, date) in reminders where scheduledDates[id] != date {
            schedule(id: id, date: date)
        }
    }

    private func schedule(id: ShelfItem.ID, date: Date) {
        guard let item = store.item(id: id) else { return }
        let content = UNMutableNotificationContent()
        content.title = item.title
        content.body = item.text ?? item.todoText.ifEmpty(item.path ?? "点击查看对应卡片")
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        let request = UNNotificationRequest(identifier: id.uuidString, content: content, trigger: trigger)
        center.removePendingNotificationRequests(withIdentifiers: [id.uuidString])
        center.add(request)
        scheduledDates[id] = date
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           let id = UUID(uuidString: response.notification.request.identifier) {
            onReveal?(id)
        }
        completionHandler()
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String {
        isEmpty ? fallback : self
    }
}
