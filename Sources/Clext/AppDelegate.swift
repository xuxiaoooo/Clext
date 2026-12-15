import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let clipboardManager = ClipboardManager()
    private let noteStore = NoteStore()
    private let toastController = ToastController()
    private lazy var screenshotManager = ScreenshotManager { [weak self] message in
        self?.toastController.show(message)
    }
    private lazy var popoverController = PopoverViewController(clipboardManager: clipboardManager, noteStore: noteStore)
    private lazy var settingsWindowController = SettingsWindowController()
    private let popover = NSPopover()
    private var statusItem: NSStatusItem!
    private var hotKey: GlobalHotKey?
    private var localEventMonitor: Any?
    private var previousApplication: NSRunningApplication?
    private var lastQuitAttempt = Date.distantPast
    private var isTransitioning = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        configureMainMenu()
        configureStatusItem()
        configurePopover()
        configureKeyboardShortcuts()

        clipboardManager.start()
        hotKey = GlobalHotKey { [weak self] in
            Task { @MainActor in
                self?.startScreenshot()
            }
        }
        if hotKey?.register() != true {
            toastController.show("⌃⌘A 注册失败，请关闭占用该快捷键的应用", duration: 3)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if settingsWindowController.window?.isVisible != true {
            showPopover()
        }
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let now = Date()
        if now.timeIntervalSince(lastQuitAttempt) <= 2 {
            return .terminateNow
        }

        lastQuitAttempt = now
        popoverController.saveNote()
        toastController.show("再次按下 ⌘Q 退出 Clext", duration: 2)
        return .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        popoverController.saveNote()
        clipboardManager.stop()
        hotKey = nil
        if let localEventMonitor {
            NSEvent.removeMonitor(localEventMonitor)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        popoverController.saveNote()
        if !isTransitioning {
            restorePreviousApplication()
        }
    }

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }
        button.image = NSImage(systemSymbolName: "doc.plaintext", accessibilityDescription: "Clext")
        button.image?.isTemplate = true
        button.toolTip = "Clext"
        button.target = self
        button.action = #selector(togglePopover)
    }

    private func configurePopover() {
        popover.contentSize = NSSize(width: 320, height: 390)
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = popoverController
        popover.delegate = self

        popoverController.onOpenSettings = { [weak self] in
            self?.openSettings()
        }
        popoverController.onQuit = {
            NSApp.terminate(nil)
        }
    }

    private func configureMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit Clext", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: NSSelectorFromString("undo:"), keyEquivalent: "z")
        let redoItem = editMenu.addItem(withTitle: "Redo", action: NSSelectorFromString("redo:"), keyEquivalent: "z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        let pastePlainItem = editMenu.addItem(withTitle: "Paste and Match Style", action: NSSelectorFromString("pasteAsPlainText:"), keyEquivalent: "v")
        pastePlainItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func configureKeyboardShortcuts() {
        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, NSApp.isActive else { return event }
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard modifiers == .command, let key = event.charactersIgnoringModifiers?.lowercased() else {
                return event
            }

            if key == "w" {
                if self.settingsWindowController.window?.isVisible == true {
                    self.settingsWindowController.close()
                } else if self.popover.isShown {
                    self.popover.close()
                }
                return nil
            }
            if key == "q" {
                NSApp.terminate(nil)
                return nil
            }
            return event
        }
    }

    @objc private func togglePopover() {
        if popover.isShown {
            popover.close()
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        previousApplication = NSWorkspace.shared.frontmostApplication
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    private func openSettings() {
        transitionFromPopover()
        NSApp.activate(ignoringOtherApps: true)
        settingsWindowController.showWindow(nil)
    }

    private func startScreenshot() {
        transitionFromPopover()
        screenshotManager.begin()
    }

    private func transitionFromPopover() {
        isTransitioning = true
        if popover.isShown {
            popover.close()
        }
        previousApplication = nil
        DispatchQueue.main.async { [weak self] in
            self?.isTransitioning = false
        }
    }

    private func restorePreviousApplication() {
        if let previousApplication, previousApplication.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousApplication.activate(options: [])
        }
        previousApplication = nil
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
