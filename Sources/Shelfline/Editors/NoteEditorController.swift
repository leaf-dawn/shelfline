import AppKit

final class NoteEditorController: NSObject, NSWindowDelegate, NSTextViewDelegate {
    let panel: NSPanel

    private let textView = NSTextView()
    private let onSave: (String) -> Void
    private let onDraftChange: ((String) -> Void)?
    private var draftTimer: Timer?
    private var isSaving = false

    init(text: String = "", onSave: @escaping (String) -> Void, onDraftChange: ((String) -> Void)? = nil) {
        self.onSave = onSave
        self.onDraftChange = onDraftChange
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 320),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        panel.title = "Shelfline 便签"
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.center()

        let content = NSView(frame: panel.contentView?.bounds ?? .zero)
        content.autoresizingMask = [.width, .height]
        panel.contentView?.addSubview(content)

        let scroll = NSScrollView(frame: NSRect(x: 16, y: 60, width: 448, height: 244))
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        textView.frame = scroll.bounds
        textView.autoresizingMask = [.width, .height]
        textView.isRichText = false
        textView.font = .systemFont(ofSize: 15)
        textView.string = text
        textView.delegate = self
        scroll.documentView = textView
        content.addSubview(scroll)

        let cancel = NSButton(title: "关闭", target: self, action: #selector(cancel))
        cancel.frame = NSRect(x: 268, y: 14, width: 88, height: 32)
        cancel.autoresizingMask = [.minXMargin, .maxYMargin]
        content.addSubview(cancel)

        let save = NSButton(title: "保存", target: self, action: #selector(save))
        save.frame = NSRect(x: 372, y: 14, width: 92, height: 32)
        save.autoresizingMask = [.minXMargin, .maxYMargin]
        save.keyEquivalent = "\r"
        content.addSubview(save)
    }

    deinit {
        draftTimer?.invalidate()
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(textView)
    }

    func textDidChange(_ notification: Notification) {
        draftTimer?.invalidate()
        draftTimer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: false) { [weak self] _ in
            self?.flushDraft()
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard !isSaving else { return }
        flushDraft()
    }

    private func flushDraft() {
        draftTimer?.invalidate()
        draftTimer = nil
        onDraftChange?(textView.string)
    }

    @objc private func save() {
        let text = textView.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draftTimer?.invalidate()
        isSaving = true
        onSave(text)
        onDraftChange?("")
        panel.close()
    }

    @objc private func cancel() {
        panel.close()
    }
}
