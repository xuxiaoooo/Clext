import AppKit

@MainActor
final class ClipboardManager: NSObject {
    static let automaticCleaningKey = "automaticallyClearsFormatting"

    private let pasteboard = NSPasteboard.general
    private var lastChangeCount: Int
    private var timer: Timer?

    var automaticallyClearsFormatting: Bool {
        didSet {
            guard automaticallyClearsFormatting != oldValue else { return }
            UserDefaults.standard.set(automaticallyClearsFormatting, forKey: Self.automaticCleaningKey)
            lastChangeCount = pasteboard.changeCount
            automaticallyClearsFormatting ? start() : stop()
        }
    }

    override init() {
        automaticallyClearsFormatting = UserDefaults.standard.object(forKey: Self.automaticCleaningKey) as? Bool ?? true
        lastChangeCount = pasteboard.changeCount
        super.init()
    }

    func start() {
        stop()
        guard automaticallyClearsFormatting else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.processClipboardIfNeeded()
            }
        }
        timer?.tolerance = 0.15
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    @discardableResult
    func clearFormattingNow() -> Bool {
        clearFormatting(expectedChangeCount: nil, onlyRichText: false)
    }

    private func processClipboardIfNeeded() {
        let changeCount = pasteboard.changeCount
        guard changeCount != lastChangeCount else { return }
        lastChangeCount = changeCount

        guard automaticallyClearsFormatting else { return }
        clearFormatting(expectedChangeCount: changeCount, onlyRichText: true)
    }

    @discardableResult
    private func clearFormatting(expectedChangeCount: Int?, onlyRichText: Bool) -> Bool {
        let types = Set(pasteboard.types ?? [])
        let protectedTypes: Set<NSPasteboard.PasteboardType> = [.fileURL, .png, .tiff, .pdf]
        guard types.isDisjoint(with: protectedTypes),
              let text = pasteboard.string(forType: .string) else {
            return false
        }

        let richTextTypes: Set<NSPasteboard.PasteboardType> = [.rtf, .rtfd, .html]
        if onlyRichText && types.isDisjoint(with: richTextTypes) {
            return false
        }

        if let expectedChangeCount, pasteboard.changeCount != expectedChangeCount {
            return false
        }

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        lastChangeCount = pasteboard.changeCount
        return true
    }
}
