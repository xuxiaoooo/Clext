import AppKit
import CoreGraphics
import ScreenCaptureKit
import ImageIO
import UniformTypeIdentifiers

private final class ScreenshotPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class SelectionView: NSView {
    let screen: NSScreen
    var onSelection: (NSRect, NSScreen) -> Void = { _, _ in }
    var onCancel: () -> Void = {}

    private var startPoint: NSPoint?
    private let shades = (0..<4).map { _ in CALayer() }
    private let outline = CALayer()
    private var selection = NSRect.zero {
        didSet { updateOverlay() }
    }

    init(screen: NSScreen) {
        self.screen = screen
        super.init(frame: NSRect(origin: .zero, size: screen.frame.size))
        wantsLayer = true
        for shade in shades {
            shade.backgroundColor = NSColor.black.withAlphaComponent(0.22).cgColor
            layer?.addSublayer(shade)
        }
        outline.borderWidth = 1
        outline.borderColor = NSColor.white.cgColor
        layer?.addSublayer(outline)
        updateOverlay()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        startPoint = convert(event.locationInWindow, from: nil)
        selection = NSRect(origin: startPoint ?? .zero, size: .zero)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let startPoint else { return }
        let currentPoint = convert(event.locationInWindow, from: nil)
        selection = NSRect(
            x: min(startPoint.x, currentPoint.x),
            y: min(startPoint.y, currentPoint.y),
            width: abs(currentPoint.x - startPoint.x),
            height: abs(currentPoint.y - startPoint.y)
        ).intersection(bounds)
    }

    override func mouseUp(with event: NSEvent) {
        mouseDragged(with: event)
        guard selection.width >= 3, selection.height >= 3 else {
            startPoint = nil
            selection = .zero
            return
        }

        let globalRect = NSRect(
            x: screen.frame.minX + selection.minX,
            y: screen.frame.minY + selection.minY,
            width: selection.width,
            height: selection.height
        )
        startPoint = nil
        onSelection(globalRect, screen)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onCancel()
        } else {
            super.keyDown(with: event)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        onCancel()
    }

    // Move four solid layers instead of rasterizing a screen-sized path for each drag event.
    private func updateOverlay() {
        let r = selection.isEmpty ? .zero : selection
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shades[0].frame = CGRect(x: 0, y: 0, width: bounds.width, height: r.minY)
        shades[1].frame = CGRect(x: 0, y: r.maxY, width: bounds.width, height: bounds.height - r.maxY)
        shades[2].frame = CGRect(x: 0, y: r.minY, width: r.minX, height: r.height)
        shades[3].frame = CGRect(x: r.maxX, y: r.minY, width: bounds.width - r.maxX, height: r.height)
        outline.frame = r
        CATransaction.commit()
    }
}

@MainActor
final class ScreenshotManager {
    private let onMessage: (String) -> Void
    private var panels: [NSPanel] = []
    private var isActive = false
    private var previousApplication: NSRunningApplication?

    init(onMessage: @escaping (String) -> Void) {
        self.onMessage = onMessage
    }

    func begin(returnTo application: NSRunningApplication?) {
        guard !isActive else { return }
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            onMessage("请在系统设置中允许 Clext 屏幕录制")
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
            return
        }

        isActive = true
        previousApplication = application
        NSApp.unhide(nil)
        NSApp.activate()

        for screen in NSScreen.screens {
            let panel = ScreenshotPanel(
                contentRect: screen.frame,
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.hidesOnDeactivate = false
            panel.hasShadow = false

            let selectionView = SelectionView(screen: screen)
            selectionView.onSelection = { [weak self] rect, selectedScreen in
                self?.capture(rect: rect, screen: selectedScreen)
            }
            selectionView.onCancel = { [weak self] in
                self?.cancel()
            }
            panel.contentView = selectionView
            panel.makeFirstResponder(selectionView)
            panel.orderFrontRegardless()
            panels.append(panel)
        }

        let activePanel = panels.first { $0.frame.contains(NSEvent.mouseLocation) } ?? panels.first
        activePanel?.makeKeyAndOrderFront(nil)
        NSCursor.crosshair.set()
    }

    func cancel() {
        guard !panels.isEmpty else { return }
        closePanels()
        isActive = false
        restorePreviousApplication()
    }

    private func capture(rect: NSRect, screen: NSScreen) {
        guard !panels.isEmpty else { return }
        closePanels()
        restorePreviousApplication()
        let pasteboard = NSPasteboard.general
        let changeCount = pasteboard.changeCount
        Task {
            defer { isActive = false }
            do {
                // Let the window server remove our selection outline before the next frame.
                try await Task.sleep(for: .milliseconds(32))
                let image = try await captureImage(rect: rect, screen: screen)
                let png = try await Task.detached(priority: .userInitiated) {
                    try Self.encodePNG(image)
                }.value
                guard pasteboard.changeCount == changeCount else {
                    onMessage("剪贴板已更新，未覆盖新内容")
                    return
                }
                pasteboard.clearContents()
                onMessage(pasteboard.setData(png, forType: .png) ? "截图已复制" : "无法复制截图")
            } catch {
                onMessage("截图失败，请重试")
            }
        }
    }

    nonisolated static func encodePNG(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw ScreenshotError.pngEncodingFailed
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw ScreenshotError.pngEncodingFailed }
        return data as Data
    }

    // AppKit uses a bottom-left origin. ScreenCaptureKit uses a top-left origin.
    nonisolated static func sourceRect(_ rect: CGRect, on frame: CGRect) -> CGRect {
        CGRect(x: rect.minX - frame.minX, y: frame.maxY - rect.maxY, width: rect.width, height: rect.height)
            .integral.intersection(CGRect(origin: .zero, size: frame.size))
    }

    private func captureImage(rect: NSRect, screen: NSScreen) async throws -> CGImage {
        let source = Self.sourceRect(rect, on: screen.frame)
        guard !source.isEmpty,
              let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            throw ScreenshotError.invalidSelection
        }
        let displayID = CGDirectDisplayID(screenNumber.uint32Value)
        let width = Int(source.width * screen.backingScaleFactor)
        let height = Int(source.height * screen.backingScaleFactor)
        if #available(macOS 26, *) {
            let origin = CGDisplayBounds(displayID).origin
            let region = source.offsetBy(dx: origin.x, dy: origin.y)
            let config = SCScreenshotConfiguration()
            config.showsCursor = false
            config.width = width
            config.height = height
            config.dynamicRange = .sdr
            let output = try await SCScreenshotManager.captureScreenshot(rect: region, configuration: config)
            guard let image = output.sdrImage else { throw ScreenshotError.invalidSelection }
            return image
        }

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw ScreenshotError.displayNotFound
        }
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let config = SCStreamConfiguration()
        config.showsCursor = false
        config.sourceRect = source
        config.width = width
        config.height = height
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    private func closePanels() {
        panels.forEach { $0.orderOut(nil) }
        panels.removeAll()
        NSCursor.arrow.set()
    }

    private func restorePreviousApplication() {
        if NSApp.isActive, let previousApplication, previousApplication.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousApplication.activate(options: [])
        }
        previousApplication = nil
    }

    private enum ScreenshotError: Error {
        case displayNotFound
        case invalidSelection
        case pngEncodingFailed
    }
}
