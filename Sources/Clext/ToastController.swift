import AppKit

@MainActor
final class ToastController {
    private var panel: NSPanel?
    private var label: NSTextField?
    private var hideWorkItem: DispatchWorkItem?

    func show(_ message: String, duration: TimeInterval = 1.5) {
        hideWorkItem?.cancel()

        let panel = panel ?? makePanel()
        self.panel = panel
        guard let label else { return }
        label.stringValue = message
        label.sizeToFit()

        let width = max(180, label.frame.width + 36)
        let height: CGFloat = 40
        let screen = NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
        panel.setFrame(NSRect(
            x: visibleFrame.midX - width / 2,
            y: visibleFrame.minY + 54,
            width: width,
            height: height
        ), display: true)
        label.frame.origin = NSPoint(x: (width - label.frame.width) / 2, y: (height - label.frame.height) / 2)
        panel.orderFrontRegardless()

        let workItem = DispatchWorkItem { [weak self] in
            self?.panel?.orderOut(nil)
        }
        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: workItem)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 180, height: 40), styleMask: .borderless, backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

        let background = NSVisualEffectView(frame: panel.contentView?.bounds ?? .zero)
        background.autoresizingMask = [.width, .height]
        background.material = .hudWindow
        background.blendingMode = .withinWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 10
        background.layer?.masksToBounds = true
        panel.contentView?.addSubview(background)

        let label = NSTextField(labelWithString: "")
        self.label = label
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .labelColor
        background.addSubview(label)
        return panel
    }
}
