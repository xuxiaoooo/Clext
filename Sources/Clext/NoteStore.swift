import Foundation

@MainActor
final class NoteStore {
    private let fileURL: URL
    private var saveWorkItem: DispatchWorkItem?

    init() {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Clext", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("note.txt")
    }

    func load() -> String {
        (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
    }

    func scheduleSave(_ text: String) {
        saveWorkItem?.cancel()
        let workItem = DispatchWorkItem { [fileURL] in
            try? text.write(to: fileURL, atomically: true, encoding: .utf8)
        }
        saveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: workItem)
    }

    func saveImmediately(_ text: String) {
        saveWorkItem?.cancel()
        try? text.write(to: fileURL, atomically: true, encoding: .utf8)
    }
}
