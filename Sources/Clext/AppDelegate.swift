import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let clipboardManager = ClipboardManager()
    private let toastController = ToastController()
    private lazy var screenshotManager = ScreenshotManager { [weak self] message in
        self?.toastController.show(message)
    }
    private var settings: SettingsWindowController?
    private var popover: NSPopover?
    private var controller: PopoverViewController? { popover?.contentViewController as? PopoverViewController }
    private var statusItem: NSStatusItem!
    private var hotKey: GlobalHotKey?
    private var previousApplication: NSRunningApplication?

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMainMenu()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "doc.plaintext", accessibilityDescription: "Clext")
            button.image?.isTemplate = true
            button.toolTip = "Clext"
            button.target = self
            button.action = #selector(togglePopover)
        }

        clipboardManager.start()
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(suspendCleaning), name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(resumeCleaning), name: NSWorkspace.screensDidWakeNotification, object: nil)
        hotKey = GlobalHotKey { [weak self] in self?.startScreenshot() }
        if hotKey?.register() != true {
            toastController.show("⌃⌘A 已被占用，可从菜单栏选择“区域截图”", duration: 3)
        }
    }

    @objc private func suspendCleaning() { clipboardManager.stop() }
    @objc private func resumeCleaning() { clipboardManager.start() }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if let settings, settings.window?.isVisible == true {
            settings.showWindow(nil)
        } else if popover?.isShown != true {
            showPopover()
        }
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard controller?.finishSaving() == false else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "笔记未能保存"
        alert.informativeText = "请先将笔记复制到安全的位置。现在退出会丢失未保存的更改。"
        alert.addButton(withTitle: "取消")
        alert.addButton(withTitle: "仍然退出")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        clipboardManager.stop()
        hotKey = nil
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    func applicationDidResignActive(_ notification: Notification) {
        previousApplication = nil
        screenshotManager.cancel()
    }

    func popoverDidClose(_ notification: Notification) {
        controller?.saveNote()
        if NSApp.isActive, let previousApplication, !previousApplication.isTerminated {
            previousApplication.activate(options: [])
        }
        previousApplication = nil
    }

    private func makePopover() -> NSPopover {
        let controller = PopoverViewController(clipboardManager: clipboardManager, noteStore: NoteStore())
        controller.onOpenSettings = { [weak self] in self?.openSettings() }
        controller.onScreenshot = { [weak self] in self?.startScreenshot() }
        controller.onQuit = { NSApp.terminate(nil) }
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = false
        popover.contentViewController = controller
        popover.delegate = self
        return popover
    }

    private func configureMainMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "设置…", action: #selector(openSettings), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 Clext", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let fileItem = NSMenuItem()
        let fileMenu = NSMenu(title: "文件")
        fileMenu.addItem(withTitle: "关闭", action: #selector(closeCurrentWindow), keyEquivalent: "w").target = self
        fileItem.submenu = fileMenu
        mainMenu.addItem(fileItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: NSSelectorFromString("undo:"), keyEquivalent: "z")
        editMenu.addItem(withTitle: "重做", action: NSSelectorFromString("redo:"), keyEquivalent: "z")
            .keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "粘贴并匹配样式", action: #selector(NSTextView.pasteAsPlainText(_:)), keyEquivalent: "v")
            .keyEquivalentModifierMask = [.command, .option, .shift]
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)
        NSApp.mainMenu = mainMenu
    }

    @objc private func closeCurrentWindow() {
        if popover?.isShown == true {
            popover?.close()
        } else {
            (NSApp.keyWindow ?? settings?.window)?.performClose(nil)
        }
    }

    @objc private func togglePopover() {
        if popover?.isShown == true { popover?.close() } else { showPopover() }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        if popover == nil { popover = makePopover() }
        previousApplication = NSApp.isActive ? nil : NSWorkspace.shared.frontmostApplication
        NSApp.activate()
        popover?.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    @objc private func openSettings() {
        previousApplication = nil
        popover?.close()
        NSApp.activate()
        if settings == nil { settings = SettingsWindowController() }
        settings?.showWindow(nil)
    }

    private func startScreenshot() {
        let application = previousApplication ?? NSWorkspace.shared.frontmostApplication
        previousApplication = nil
        popover?.close()
        screenshotManager.begin(returnTo: application)
    }
}

@main
enum ClextApp {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) {
            application.run()
        }
    }
}
