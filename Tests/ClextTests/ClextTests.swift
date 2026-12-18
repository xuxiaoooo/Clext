import AppKit
import Testing
@testable import Clext

@MainActor
struct ClextTests {
    private func withClipboard(_ run: (ClipboardManager, NSPasteboard) throws -> Void) rethrows {
        let pasteboard = NSPasteboard.withUniqueName()
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let manager = ClipboardManager(pasteboard: pasteboard, defaults: defaults)
        defer {
            manager.stop()
            defaults.removePersistentDomain(forName: suite)
            pasteboard.releaseGlobally()
        }
        try run(manager, pasteboard)
    }

    private func richText(_ text: String = "你好 👋\n第二行") -> NSPasteboardItem {
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setString("<p>\(text)</p>", forType: .html)
        return item
    }

    @Test func cleaningPreservesUnicodeAndSkipsPlainText() {
        withClipboard { manager, board in
            board.writeObjects([richText()])
            #expect(manager.clearFormattingNow() == .cleared)
            #expect(board.string(forType: .string) == "你好 👋\n第二行")
            #expect(board.types?.contains(.html) == false)
            let count = board.changeCount
            #expect(manager.clearFormattingNow() == .plainText)
            #expect(board.changeCount == count)
        }
    }

    @Test func automaticCleaningOnlyTouchesNewCopiesWhenEnabled() {
        withClipboard { manager, board in
            board.writeObjects([richText()])
            manager.start()
            manager.processClipboardIfNeeded()
            #expect(board.types?.contains(.html) == true)
            board.clearContents()
            board.writeObjects([richText("新内容")])
            manager.processClipboardIfNeeded()
            #expect(board.types?.contains(.html) == false)
            manager.automaticallyClearsFormatting = false
            board.clearContents()
            board.writeObjects([richText()])
            manager.processClipboardIfNeeded()
            #expect(board.types?.contains(.html) == true)
        }
    }

    @Test func protectedItemsAndMultipleSelectionsStayIntact() {
        withClipboard { manager, board in
            let types: [NSPasteboard.PasteboardType] = [.fileURL, .png, .tiff, .pdf, .init("public.jpeg"),
                .init("org.nspasteboard.ConcealedType"), .init("org.nspasteboard.TransientType")]
            for type in types {
                board.clearContents()
                let item = richText()
                item.setData(Data([0]), forType: type)
                board.writeObjects([item])
                let count = board.changeCount
                #expect(manager.clearFormattingNow() == .unsupported)
                #expect(board.changeCount == count)
            }
            board.clearContents()
            board.writeObjects([richText(), richText("另一个")])
            #expect(manager.clearFormattingNow() == .unsupported)
            #expect(board.pasteboardItems?.count == 2)
        }
    }

    @Test func savesOnlyDirtyNotesAndFinishesLatestRevision() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let file = folder.appendingPathComponent("note.txt")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = NoteStore(fileURL: file)
        #expect(try store.load() == "")
        #expect(store.finishSaving("不应写入"))
        #expect(!FileManager.default.fileExists(atPath: file.path))
        store.scheduleSave { "一" }
        store.saveIfNeeded("一")
        store.scheduleSave { "二" }
        #expect(store.finishSaving("二"))
        #expect(try store.load() == "二")
        store.saveIfNeeded("不应覆盖")
        #expect(store.finishSaving("不应覆盖"))
        #expect(try store.load() == "二")
    }

    @Test func burstOfEditsTakesOneSnapshot() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = NoteStore(fileURL: folder.appendingPathComponent("note.txt"))
        defer { try? FileManager.default.removeItem(at: folder) }
        var snapshots = 0
        for index in 1...100 {
            store.scheduleSave {
                snapshots += 1
                return "第\(index)次编辑"
            }
        }
        #expect(snapshots == 0)
        for _ in 0..<40 where snapshots == 0 {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(snapshots == 1)
        #expect(store.finishSaving("不应重复写入"))
        #expect(try store.load() == "第100次编辑")
    }

    @Test func detectsWriteFailure() {
        let store = NoteStore(fileURL: URL(fileURLWithPath: "/dev/null/note.txt"))
        store.scheduleSave { "无法写入" }
        #expect(!store.finishSaving("无法写入"))
    }

    @Test func captureUsesDisplayLocalCoordinates() {
        let frame = CGRect(x: -1440, y: 800, width: 1440, height: 900)
        let selection = CGRect(x: -1400, y: 1500, width: 200, height: 125)
        #expect(ScreenshotManager.sourceRect(selection, on: frame) == CGRect(x: 40, y: 75, width: 200, height: 125))
        #expect(ScreenshotManager.sourceRect(frame, on: frame) == CGRect(origin: .zero, size: frame.size))
        #expect(ScreenshotManager.sourceRect(.zero, on: frame).isEmpty)
    }

    @Test func encodesOnlyRequestedPixelSize() throws {
        let context = try #require(CGContext(data: nil, width: 480, height: 240, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try #require(context.makeImage())
        let png = try ScreenshotManager.encodePNG(image)
        let bitmap = try #require(NSBitmapImageRep(data: png))
        #expect(bitmap.pixelsWide == 480 && bitmap.pixelsHigh == 240)
    }
}
