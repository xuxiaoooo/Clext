import AppKit
import CoreGraphics
import ServiceManagement

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let loginSwitch = NSSwitch()
    private let permissionLabel = NSTextField(labelWithString: "")
    private let permissionButton = NSButton()
    private let pasteboardLabel = NSTextField(labelWithString: "")
    private let updateButton = NSButton(title: "检查更新…", target: nil, action: nil)

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 392, height: 278),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Clext 设置"
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("ClextSettings")
        self.init(window: window)
        window.delegate = self
        buildContent()
    }

    override func showWindow(_ sender: Any?) {
        updatePermissionStatus()
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        updatePermissionStatus()
    }

    private func buildContent() {
        guard let view = window?.contentView else { return }
        let group = PanelBackground(frame: NSRect(x: 20, y: 68, width: 352, height: 194), style: .surface)
        view.addSubview(group)

        func row(_ title: String, symbol: String, y: CGFloat, detail: NSTextField? = nil, action: NSControl? = nil) {
            let image = NSImageView(frame: NSRect(x: 35, y: y - 10, width: 20, height: 20))
            image.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            image.contentTintColor = .controlAccentColor
            view.addSubview(image)
            let label = NSTextField(labelWithString: title)
            label.frame = NSRect(x: 63, y: y - 9, width: 116, height: 18)
            view.addSubview(label)
            if let action {
                action.sizeToFit()
                action.frame.origin = NSPoint(x: 356 - action.frame.width, y: y - action.frame.height / 2)
                action.setAccessibilityLabel(title)
                view.addSubview(action)
            }
            if let detail {
                detail.textColor = .secondaryLabelColor
                detail.alignment = .right
                let right = action.map { $0.frame.minX - 10 } ?? 356
                detail.frame = NSRect(x: 169, y: y - 9, width: right - 169, height: 18)
                view.addSubview(detail)
            }
            if y > 100 {
                let separator = NSBox(frame: NSRect(x: 63, y: y - 25, width: 293, height: 1))
                separator.boxType = .separator
                view.addSubview(separator)
            }
        }

        loginSwitch.target = self
        loginSwitch.action = #selector(toggleLaunchAtLogin)
        row("登录时打开", symbol: "power", y: 237, action: loginSwitch)
        let shortcut = NSTextField(labelWithString: "⌃⌘A")
        shortcut.font = .systemFont(ofSize: 13, weight: .medium)
        row("区域截图", symbol: "viewfinder", y: 189, detail: shortcut)

        permissionButton.title = "管理…"
        permissionButton.target = self
        permissionButton.action = #selector(openScreenRecordingSettings)
        row("屏幕录制", symbol: "display", y: 141, detail: permissionLabel, action: permissionButton)
        var privacyButton: NSButton?
        if #available(macOS 15.4, *) {
            privacyButton = NSButton(title: "管理…", target: self, action: #selector(openPasteboardSettings))
        }
        row("剪贴板访问", symbol: "doc.on.clipboard", y: 93, detail: pasteboardLabel, action: privacyButton)

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let versionLabel = NSTextField(labelWithString: "Clext \(version)")
        versionLabel.textColor = .secondaryLabelColor
        versionLabel.frame = NSRect(x: 22, y: 25, width: 160, height: 18)
        view.addSubview(versionLabel)
        updateButton.target = self
        updateButton.action = #selector(checkForUpdates)
        updateButton.frame = NSRect(x: 267, y: 19, width: 106, height: 30)
        view.addSubview(updateButton)
    }

    private func updatePermissionStatus() {
        let status = SMAppService.mainApp.status
        loginSwitch.state = status == .enabled || status == .requiresApproval ? .on : .off
        let granted = CGPreflightScreenCaptureAccess()
        permissionLabel.stringValue = granted ? "已允许" : "未授权"
        permissionButton.title = granted ? "管理…" : "授权…"
        if #available(macOS 15.4, *) {
            switch NSPasteboard.general.accessBehavior {
            case .alwaysAllow: pasteboardLabel.stringValue = "已允许"
            case .alwaysDeny: pasteboardLabel.stringValue = "已拒绝"
            case .ask: pasteboardLabel.stringValue = "每次询问"
            default: pasteboardLabel.stringValue = "系统默认"
            }
        } else {
            pasteboardLabel.stringValue = "系统默认"
        }
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if loginSwitch.state == .on {
                try SMAppService.mainApp.register()
                if SMAppService.mainApp.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            loginSwitch.state = SMAppService.mainApp.status == .enabled ? .on : .off
            let alert = NSAlert()
            alert.messageText = "无法更改登录设置"
            alert.informativeText = "请确认 Clext 已安装到“应用程序”，并检查系统设置中的登录项。"
            if let window {
                alert.beginSheetModal(for: window)
            }
        }
    }

    @objc private func checkForUpdates() {
        updateButton.isEnabled = false
        updateButton.title = "检查中…"
        Task {
            defer {
                updateButton.isEnabled = true
                updateButton.title = "检查更新…"
            }
            do {
                switch try await UpdateChecker.checkForUpdates() {
                case .current(let version):
                    showUpdateAlert(title: "已是最新版本", message: "当前版本为 Clext \(version)。")
                case .available(let version, let releaseURL):
                    let alert = NSAlert()
                    alert.messageText = "发现 Clext \(version)"
                    alert.informativeText = "将打开版本发布页。退出 Clext 后用新版替换旧应用，笔记和设置会保留。"
                    alert.addButton(withTitle: "下载更新")
                    alert.addButton(withTitle: "取消")
                    guard let window else { return }
                    alert.beginSheetModal(for: window) { response in
                        if response == .alertFirstButtonReturn {
                            NSWorkspace.shared.open(releaseURL)
                        }
                    }
                }
            } catch {
                showUpdateAlert(title: "检查更新失败", message: "请检查网络连接后重试。")
            }
        }
    }

    private func showUpdateAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        if let window {
            alert.beginSheetModal(for: window)
        }
    }

    @objc private func openScreenRecordingSettings() {
        if !CGPreflightScreenCaptureAccess() {
            if CGRequestScreenCaptureAccess() {
                updatePermissionStatus()
                return
            }
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
        updatePermissionStatus()
    }

    @objc private func openPasteboardSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Pasteboard") {
            NSWorkspace.shared.open(url)
        }
    }
}
