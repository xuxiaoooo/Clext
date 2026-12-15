import AppKit
import CoreGraphics
import ServiceManagement

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let launchCheckbox = NSButton(checkboxWithTitle: "开机启动", target: nil, action: nil)
    private let permissionLabel = NSTextField(labelWithString: "")
    private let updateButton = NSButton(title: "检查更新…", target: nil, action: nil)

    convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 208),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Clext 设置"
        window.isReleasedWhenClosed = false
        window.center()
        self.init(window: window)
        window.delegate = self
        buildContent()
        updatePermissionStatus()
    }

    override func showWindow(_ sender: Any?) {
        updatePermissionStatus()
        super.showWindow(sender)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        launchCheckbox.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    private func buildContent() {
        guard let contentView = window?.contentView else { return }

        launchCheckbox.target = self
        launchCheckbox.action = #selector(toggleLaunchAtLogin)
        launchCheckbox.state = SMAppService.mainApp.status == .enabled ? .on : .off
        launchCheckbox.frame = NSRect(x: 24, y: 158, width: 170, height: 24)
        contentView.addSubview(launchCheckbox)

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let versionLabel = NSTextField(labelWithString: "Clext \(version)")
        versionLabel.alignment = .right
        versionLabel.textColor = .secondaryLabelColor
        versionLabel.frame = NSRect(x: 214, y: 158, width: 142, height: 24)
        contentView.addSubview(versionLabel)

        let separator = NSView(frame: NSRect(x: 24, y: 140, width: 332, height: 1))
        separator.wantsLayer = true
        separator.layer?.backgroundColor = NSColor.separatorColor.cgColor
        contentView.addSubview(separator)

        let screenshotLabel = NSTextField(labelWithString: "区域截图")
        screenshotLabel.font = .systemFont(ofSize: 13, weight: .medium)
        screenshotLabel.frame = NSRect(x: 24, y: 101, width: 100, height: 22)
        contentView.addSubview(screenshotLabel)

        let shortcutLabel = NSTextField(labelWithString: "⌃⌘A　·　PNG 自动复制")
        shortcutLabel.textColor = .secondaryLabelColor
        shortcutLabel.frame = NSRect(x: 128, y: 101, width: 228, height: 22)
        contentView.addSubview(shortcutLabel)

        permissionLabel.font = .systemFont(ofSize: 12)
        permissionLabel.textColor = .secondaryLabelColor
        permissionLabel.frame = NSRect(x: 24, y: 61, width: 332, height: 22)
        contentView.addSubview(permissionLabel)

        let permissionButton = NSButton(title: "管理屏幕录制权限", target: self, action: #selector(openScreenRecordingSettings))
        permissionButton.bezelStyle = .rounded
        permissionButton.controlSize = .small
        permissionButton.frame = NSRect(x: 24, y: 20, width: 156, height: 26)
        contentView.addSubview(permissionButton)

        updateButton.target = self
        updateButton.action = #selector(checkForUpdates)
        updateButton.bezelStyle = .rounded
        updateButton.controlSize = .small
        updateButton.frame = NSRect(x: 196, y: 20, width: 160, height: 26)
        contentView.addSubview(updateButton)
    }

    private func updatePermissionStatus() {
        let granted = CGPreflightScreenCaptureAccess()
        permissionLabel.stringValue = granted ? "屏幕录制权限已允许" : "首次截图前需要允许屏幕录制权限"
        permissionLabel.textColor = granted ? .secondaryLabelColor : .systemOrange
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if launchCheckbox.state == .on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            launchCheckbox.state = SMAppService.mainApp.status == .enabled ? .on : .off
            let alert = NSAlert()
            alert.messageText = "无法更改开机启动设置"
            alert.informativeText = error.localizedDescription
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
                    alert.informativeText = "将打开 GitHub Release。下载后替换旧应用，笔记和设置会保留。"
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
            _ = CGRequestScreenCaptureAccess()
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
        updatePermissionStatus()
    }
}
