import AppKit

enum ReminderEditor {
    static func show(for item: ShelfItem, store: ShelfStore) {
        let alert = NSAlert()
        alert.messageText = "设置提醒"
        alert.informativeText = "到达时间后，Shelfline 会发送系统通知。"
        alert.addButton(withTitle: "设置提醒")
        alert.addButton(withTitle: "取消")
        alert.addButton(withTitle: "移除提醒")

        let picker = NSDatePicker(frame: NSRect(x: 0, y: 0, width: 280, height: 32))
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = [.yearMonthDay, .hourMinute]
        picker.dateValue = item.reminderAt ?? Date().addingTimeInterval(3600)
        alert.accessoryView = picker
        NSApp.activate(ignoringOtherApps: true)
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            store.setReminder(id: item.id, date: picker.dateValue)
        case .alertThirdButtonReturn:
            store.setReminder(id: item.id, date: nil)
        default:
            break
        }
    }
}
