import AppKit

@MainActor
final class PopoverViewController: NSViewController, NSTextViewDelegate {
    private let clipboardManager: ClipboardManager
    private let noteStore: NoteStore
    private let textView = PlainTextView()
    private let clearButton = NSButton()
    private let automaticButton = NSButton()

    var onOpenSettings: () -> Void = {}
    var onQuit: () -> Void = {}

    init(clipboardManager: ClipboardManager, noteStore: NoteStore) {
        self.clipboardManager = clipboardManager
        self.noteStore = noteStore
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let contentView = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 390))
        view = contentView

        configureButton(clearButton, title: "清除格式", action: #selector(clearFormatting))
        clearButton.frame = NSRect(x: 12, y: 350, width: 296, height: 28)
        contentView.addSubview(clearButton)

        automaticButton.setButtonType(.switch)
        automaticButton.title = "自动清除格式"
        automaticButton.font = .systemFont(ofSize: 13, weight: .medium)
        automaticButton.contentTintColor = .labelColor
        automaticButton.target = self
        automaticButton.action = #selector(toggleAutomaticCleaning)
        automaticButton.frame = NSRect(x: 12, y: 316, width: 296, height: 28)
        contentView.addSubview(automaticButton)

        contentView.addSubview(makeSeparator(y: 304))

        let scrollView = NSScrollView(frame: NSRect(x: 12, y: 60, width: 296, height: 234))
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true

        textView.frame = scrollView.bounds
        textView.autoresizingMask = [.width, .height]
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsDocumentBackgroundColorChange = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.font = .systemFont(ofSize: 13)
        textView.textColor = .labelColor
        textView.textContainerInset = NSSize(width: 4, height: 6)
        textView.textContainer?.widthTracksTextView = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.delegate = self
        textView.string = noteStore.load()
        scrollView.documentView = textView
        contentView.addSubview(scrollView)

        contentView.addSubview(makeSeparator(y: 48))

        let settingsButton = NSButton()
        configureButton(settingsButton, title: "Settings…", action: #selector(openSettings))
        settingsButton.frame = NSRect(x: 12, y: 12, width: 110, height: 28)
        contentView.addSubview(settingsButton)

        let quitButton = NSButton()
        configureButton(quitButton, title: "Quit", action: #selector(quit))
        quitButton.alignment = .right
        quitButton.frame = NSRect(x: 198, y: 12, width: 110, height: 28)
        contentView.addSubview(quitButton)
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        automaticButton.state = clipboardManager.automaticallyClearsFormatting ? .on : .off
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(textView)
    }

    func saveNote() {
        noteStore.saveImmediately(textView.string)
    }

    func textDidChange(_ notification: Notification) {
        noteStore.scheduleSave(textView.string)
    }

    private func configureButton(_ button: NSButton, title: String, action: Selector) {
        button.title = title
        button.isBordered = false
        button.font = .systemFont(ofSize: 13, weight: .medium)
        button.alignment = .left
        button.contentTintColor = .labelColor
        button.target = self
        button.action = action
    }

    private func makeSeparator(y: CGFloat) -> NSView {
        let separator = NSView(frame: NSRect(x: 12, y: y, width: 296, height: 1))
        separator.wantsLayer = true
        separator.layer?.backgroundColor = NSColor.separatorColor.cgColor
        return separator
    }

    @objc private func clearFormatting() {
        let didClear = clipboardManager.clearFormattingNow()
        let temporaryTitle = didClear ? "已清除格式 ✓" : "没有可清除的文本"
        clearButton.title = temporaryTitle
        clearButton.isEnabled = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { [weak self] in
            self?.clearButton.title = "清除格式"
            self?.clearButton.isEnabled = true
        }
    }

    @objc private func toggleAutomaticCleaning() {
        clipboardManager.automaticallyClearsFormatting = automaticButton.state == .on
    }

    @objc private func openSettings() {
        onOpenSettings()
    }

    @objc private func quit() {
        saveNote()
        onQuit()
    }
}
