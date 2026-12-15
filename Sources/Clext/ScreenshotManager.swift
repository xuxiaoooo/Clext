import AppKit
import CoreGraphics
import ScreenCaptureKit

private final class ScreenshotPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class SelectionView: NSView {
    let screen: NSScreen
    var onSelection: (NSRect, NSScreen) -> Void = { _, _ in }
    var onCancel: () -> Void = {}

    private var startPoint: NSPoint?
    private var selection = NSRect.zero

    init(screen: NSScreen) {
        self.screen = screen
        super.init(frame: NSRect(origin: .zero, size: screen.frame.size))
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
        needsDisplay = true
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
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        mouseDragged(with: event)
        guard selection.width >= 3, selection.height >= 3 else {
            startPoint = nil
            selection = .zero
            needsDisplay = true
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

    override func draw(_ dirtyRect: NSRect) {
        let overlay = NSBezierPath()
        overlay.append(NSBezierPath(rect: bounds))
        if !selection.isEmpty {
            overlay.append(NSBezierPath(rect: selection))
        }
        overlay.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.22).setFill()
        overlay.fill()

        if !selection.isEmpty {
            NSColor.white.withAlphaComponent(0.95).setStroke()
            let border = NSBezierPath(rect: selection.insetBy(dx: 0.5, dy: 0.5))
            border.lineWidth = 1
            border.stroke()
        }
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

    func begin() {
        guard !isActive else { return }
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            onMessage("请在系统设置中允许 Clext 屏幕录制")
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
            return
        }

        isActive = true
        previousApplication = NSWorkspace.shared.frontmostApplication
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)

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
            panel.orderFrontRegardless()
            panels.append(panel)
        }

        panels.first?.makeKeyAndOrderFront(nil)
        NSCursor.crosshair.set()
    }

    func cancel() {
        closePanels()
        isActive = false
        restorePreviousApplication()
    }

    private func capture(rect: NSRect, screen: NSScreen) {
        closePanels()
        Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 80_000_000)
                let image = try await captureImage(rect: rect, screen: screen)
                let bitmap = NSBitmapImageRep(cgImage: image)
                guard let png = bitmap.representation(using: .png, properties: [:]) else {
                    throw ScreenshotError.pngEncodingFailed
                }
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setData(png, forType: .png)
                onMessage("已复制 PNG")
            } catch {
                onMessage("截图失败，请重试")
            }
            isActive = false
            restorePreviousApplication()
        }
    }

    private func captureImage(rect: NSRect, screen: NSScreen) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let display = content.displays.first(where: { $0.displayID == CGDirectDisplayID(screenNumber.uint32Value) }) else {
            throw ScreenshotError.displayNotFound
        }

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let configuration = SCStreamConfiguration()
        configuration.showsCursor = false
        let fullImage = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)

        let scaleX = CGFloat(fullImage.width) / screen.frame.width
        let scaleY = CGFloat(fullImage.height) / screen.frame.height
        let cropRect = CGRect(
            x: (rect.minX - screen.frame.minX) * scaleX,
            y: (screen.frame.maxY - rect.maxY) * scaleY,
            width: rect.width * scaleX,
            height: rect.height * scaleY
        ).integral.intersection(CGRect(x: 0, y: 0, width: fullImage.width, height: fullImage.height))

        guard !cropRect.isEmpty, let croppedImage = fullImage.cropping(to: cropRect) else {
            throw ScreenshotError.invalidSelection
        }
        return croppedImage
    }

    private func closePanels() {
        panels.forEach { $0.orderOut(nil) }
        panels.removeAll()
        NSCursor.arrow.set()
    }

    private func restorePreviousApplication() {
        if let previousApplication, previousApplication.bundleIdentifier != Bundle.main.bundleIdentifier {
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
