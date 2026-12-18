import Foundation

@MainActor
final class NoteStore {
    private let fileURL: URL
    private let writer = Writer()
    private var debounce: DispatchWorkItem?
    private var revision = 0
    private var queuedRevision = 0
    var onSave: ((Bool) -> Void)?

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Clext/note.txt")
    }

    func load() throws -> String {
        do {
            return try String(contentsOf: fileURL, encoding: .utf8)
        } catch CocoaError.fileReadNoSuchFile {
            return ""
        }
    }

    // Snapshot the editor only after typing pauses, not on every keystroke.
    func scheduleSave(_ snapshot: @escaping () -> String) {
        revision += 1
        debounce?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.saveIfNeeded(snapshot()) }
        debounce = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    func saveIfNeeded(_ text: @autoclosure () -> String) {
        debounce?.cancel()
        debounce = nil
        guard revision != queuedRevision else { return }
        let content = text()
        queuedRevision = revision
        writer.write(content, to: fileURL) { [weak self, revision] success in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.queuedRevision == revision else { return }
                if !success { self.queuedRevision = 0 }
                if self.revision == revision { self.onSave?(success) }
            }
        }
    }

    // Only termination needs a barrier. A closing popover can finish saving in the background.
    func finishSaving(_ text: @autoclosure () -> String) -> Bool {
        saveIfNeeded(text())
        return writer.finish()
    }

    private final class Writer: @unchecked Sendable {
        private let queue = DispatchQueue(label: "com.clext.notes", qos: .utility)
        // Only accessed on the serial writer queue, including the termination barrier.
        private var succeeded = true

        func write(_ text: String, to url: URL, completion: @escaping @Sendable (Bool) -> Void) {
            queue.async { [self] in
                do {
                    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try text.write(to: url, atomically: true, encoding: .utf8)
                    succeeded = true
                } catch {
                    succeeded = false
                }
                completion(succeeded)
            }
        }

        func finish() -> Bool { queue.sync { succeeded } }
    }
}
