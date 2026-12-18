import AppKit

@MainActor
final class PopoverViewController: NSViewController, NSTextViewDelegate {
    private let clipboardManager: ClipboardManager
    private let noteStore: NoteStore
    private let textView = PlainTextView()
    private let clearButton = NSButton()
    private let automaticSwitch = NSSwitch()
    private let automaticBackground = PanelBackground(frame: .zero, style: .automatic(false))
    private let saveStatus = NSTextField(labelWithString: "")
    private var resetFeedback: DispatchWorkItem?

    var onOpenSettings: () -> Void = {}
    var onScreenshot: () -> Void = {}
    var onQuit: () -> Void = {}

    init(clipboardManager: ClipboardManager, noteStore: NoteStore) {
        self.clipboardManager = clipboardManager
        self.noteStore = noteStore
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 344, height: 368))
        configureActions()
        configureNote()
        addFooterButton("设置…", symbol: "gearshape", action: #selector(openSettings),
                        x: 10, width: 78, hint: "设置 (⌘,)")
        addFooterButton("区域截图", symbol: "viewfinder", action: #selector(screenshot),
                        x: 118, width: 108, hint: "区域截图 (⌃⌘A)")
        addFooterButton("退出", symbol: "power", action: #selector(quit),
                        x: 266, width: 68, hint: "退出 Clext (⌘Q)")
    }

    private func configureActions() {
        let primaryFrame = NSRect(x: 16, y: 310, width: 151, height: 42)
        clearButton.frame = NSRect(origin: .zero, size: primaryFrame.size)
        clearButton.controlSize = .large
        clearButton.font = .systemFont(ofSize: 14, weight: .semibold)
        clearButton.imagePosition = .imageLeading
        clearButton.imageHugsTitle = true
        clearButton.isBordered = false
        clearButton.contentTintColor = NSColor(srgbRed: 0, green: 0.32, blue: 0.64, alpha: 1)
        clearButton.target = self
        clearButton.action = #selector(clearFormatting)
        clearButton.toolTip = "将剪贴板中的富文本转换为纯文本"
        resetClearButton()
        let background = PanelBackground(frame: primaryFrame, style: .primary)
        background.addSubview(clearButton)
        if #available(macOS 26, *), !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
            let glass = NSGlassEffectView(frame: primaryFrame)
            glass.cornerRadius = 21
            glass.tintColor = .systemTeal.withAlphaComponent(0.25)
            if #available(macOS 27, *) { glass.effectIsInteractive = true }
            background.frame.origin = .zero
            glass.contentView = background
            view.addSubview(glass)
        } else {
            view.addSubview(background)
        }

        automaticBackground.frame = NSRect(x: 177, y: 310, width: 151, height: 42)
        view.addSubview(automaticBackground)

        let label = NSButton(title: "自动清除", target: self, action: #selector(toggleFromLabel))
        label.isBordered = false
        label.contentTintColor = .labelColor
        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.frame = NSRect(x: 184, y: 315, width: 76, height: 32)
        label.toolTip = "复制富文本后自动清除格式"
        view.addSubview(label)

        automaticSwitch.target = self
        automaticSwitch.action = #selector(toggleAutomaticCleaning)
        automaticSwitch.setAccessibilityLabel("自动清除格式")
        automaticSwitch.toolTip = label.toolTip
        automaticSwitch.controlSize = .small
        automaticSwitch.sizeToFit()
        automaticSwitch.frame.origin = NSPoint(x: 313 - automaticSwitch.frame.width,
                                               y: 331 - automaticSwitch.frame.height / 2)
        view.addSubview(automaticSwitch)
    }

    private func configureNote() {
        let card = PanelBackground(frame: NSRect(x: 16, y: 48, width: 312, height: 248), style: .surface)
        view.addSubview(card)

        let icon = NSImageView(frame: NSRect(x: 30, y: 263, width: 17, height: 18))
        icon.image = NSImage(systemSymbolName: "square.and.pencil", accessibilityDescription: nil)
        icon.contentTintColor = .controlAccentColor
        view.addSubview(icon)
        let title = NSTextField(labelWithString: "纯文本笔记")
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        title.frame = NSRect(x: 51, y: 263, width: 110, height: 18)
        view.addSubview(title)

        saveStatus.font = .systemFont(ofSize: 11)
        saveStatus.alignment = .right
        saveStatus.textColor = .secondaryLabelColor
        saveStatus.frame = NSRect(x: 166, y: 263, width: 148, height: 16)
        view.addSubview(saveStatus)

        let scroll = NSScrollView(frame: NSRect(x: 23, y: 59, width: 298, height: 197))
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        textView.frame = scroll.contentView.bounds
        textView.minSize = NSSize(width: 0, height: scroll.contentSize.height)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.font = .systemFont(ofSize: 14)
        textView.textColor = .labelColor
        textView.textContainerInset = NSSize(width: 3, height: 4)
        textView.textContainer?.widthTracksTextView = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.setAccessibilityLabel("纯文本笔记")
        do {
            textView.string = try noteStore.load()
        } catch {
            textView.isEditable = false
            saveStatus.stringValue = "无法读取笔记"
            saveStatus.textColor = .systemRed
        }
        textView.delegate = self
        noteStore.onSave = { [weak self] success in
            self?.saveStatus.stringValue = success ? "已保存" : "保存失败"
            self?.saveStatus.textColor = success ? .secondaryLabelColor : .systemRed
        }
        scroll.documentView = textView
        view.addSubview(scroll)
    }

    private func addFooterButton(_ title: String, symbol: String, action: Selector,
                                 x: CGFloat, width: CGFloat, hint: String) {
        let button = NSButton(title: title, target: self, action: action)
        button.isBordered = false
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.imagePosition = .imageLeading
        button.imageHugsTitle = true
        button.contentTintColor = .secondaryLabelColor
        button.font = .systemFont(ofSize: 12, weight: .medium)
        button.toolTip = hint
        button.frame = NSRect(x: x, y: 9, width: width, height: 30)
        view.addSubview(button)
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        updateAutomaticSwitch()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(textView)
    }

    func saveNote() {
        guard isViewLoaded else { return }
        noteStore.saveIfNeeded(textView.string)
    }

    func finishSaving() -> Bool {
        !isViewLoaded || noteStore.finishSaving(textView.string)
    }

    func textDidChange(_ notification: Notification) {
        if !saveStatus.stringValue.isEmpty { saveStatus.stringValue = "" }
        noteStore.scheduleSave { [textView] in textView.string }
    }

    private func resetClearButton() {
        clearButton.title = "清除格式"
        clearButton.image = NSImage(systemSymbolName: "eraser.fill", accessibilityDescription: nil)
    }

    @objc private func clearFormatting() {
        resetFeedback?.cancel()
        let result = clipboardManager.clearFormattingNow()
        switch result {
        case .cleared: clearButton.title = "已清除格式"
        case .plainText: clearButton.title = "已是纯文本"
        case .unsupported: clearButton.title = "无可清除内容"
        case .changed: clearButton.title = "剪贴板已更新"
        case .failed: clearButton.title = "清除失败"
        case .denied: clearButton.title = "剪贴板未授权"
        }
        let symbol = result == .cleared || result == .plainText ? "checkmark" : "info.circle"
        clearButton.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        let reset = DispatchWorkItem { [weak self] in self?.resetClearButton() }
        resetFeedback = reset
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: reset)
    }

    private func updateAutomaticSwitch() {
        let enabled = clipboardManager.automaticallyClearsFormatting
        automaticSwitch.state = enabled ? .on : .off
        automaticBackground.style = .automatic(enabled)
    }

    @objc private func toggleFromLabel() {
        automaticSwitch.performClick(nil)
    }

    @objc private func toggleAutomaticCleaning() {
        clipboardManager.automaticallyClearsFormatting = automaticSwitch.state == .on
        updateAutomaticSwitch()
    }

    @objc private func openSettings() { onOpenSettings() }
    @objc private func screenshot() { onScreenshot() }
    @objc private func quit() { onQuit() }
}
