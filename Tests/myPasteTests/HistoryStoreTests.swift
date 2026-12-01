import Foundation
import AppKit
import Testing
@testable import myPasteCore

// 说明:本机只装了 Command Line Tools(无 Xcode),CLT 不携带 XCTest,
// 因此测试使用 Swift Testing(swift test 原生支持)。逻辑覆盖点与原 XCTest 计划一致。
// 若日后安装 Xcode,可按需迁移回 XCTest。
final class HistoryStoreTests {

    private var store: HistoryStore!
    private var tempDir: URL!

    init() {
        tempDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("mypaste-tests-\(UUID().uuidString)", isDirectory: true)
        store = try! HistoryStore(directory: tempDir)
    }

    deinit {
        try? FileManager.default.removeItem(at: tempDir)
    }

    private func makePNG(size: Int = 4) -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        rep.setColor(NSColor(calibratedRed: 1, green: 0, blue: 0, alpha: 1), atX: 0, y: 0)
        return rep.representation(using: .png, properties: [:])!
    }

    // MARK: - 增删查

    @Test func insertAndFetchText() {
        let id = store.insertText("Hello 世界")
        #expect(id != nil)
        let items = store.fetch()
        #expect(items.count == 1)
        #expect(items.first?.text == "Hello 世界")
        #expect(items.first?.kind == .text)
    }

    @Test func urlDetection() {
        store.insertText("https://apple.com/x?a=1")
        store.insertText("hello world")
        let items = store.fetch()
        #expect(items.first?.kind == .text)
        #expect(items.last?.kind == .url)
    }

    @Test func fileKindRoundTripAndSearch() {
        store.insertFiles(["/tmp/a 目录/b.txt", "/tmp/c.png"])
        let items = store.fetch()
        #expect(items.count == 1)
        #expect(items.first?.kind == .files)
        #expect(items.first?.filePaths == ["/tmp/a 目录/b.txt", "/tmp/c.png"])
        #expect(store.fetch(matching: "b.txt").count == 1)
    }

    @Test func deleteRemovesRowAndAttachment() throws {
        let id = try #require(store.insertImage(pngData: makePNG()))
        let item = try #require(store.item(id: id))
        let fileURL = store.url(forAttachment: try #require(item.attachmentPath))
        #expect(FileManager.default.fileExists(atPath: fileURL.path))

        store.delete(id)
        #expect(store.item(id: id) == nil)
        #expect(!FileManager.default.fileExists(atPath: fileURL.path))
    }

    @Test func searchIsCaseInsensitive() {
        store.insertText("Hello World")
        store.insertText("Swift 语言")
        #expect(store.fetch(matching: "hello").count == 1)
        #expect(store.fetch(matching: "WORLD").count == 1)
        #expect(store.fetch(matching: "语言").count == 1)
        #expect(store.fetch(matching: "zzz").count == 0)
    }

    // MARK: - 去重

    @Test func duplicateContentBumpsInsteadOfInserting() {
        store.insertText("duplicate me")
        let oldItem = store.fetch().first!
        store.insertText("duplicate me")
        #expect(store.fetch().count == 1)
        let newItem = store.fetch().first!
        #expect(newItem.createdAt > oldItem.createdAt)
    }

    // MARK: - 置顶

    @Test func togglePin() throws {
        let id = try #require(store.insertText("pin me"))
        #expect(store.item(id: id)?.pinned == false)
        store.togglePin(id)
        #expect(store.item(id: id)?.pinned == true)
        store.togglePin(id)
        #expect(store.item(id: id)?.pinned == false)
    }

    @Test func pinnedSortedFirst() throws {
        store.insertText("first")
        let id = try #require(store.insertText("pinned one"))
        store.setPinned(true, id: id)
        store.insertText("last")
        let items = store.fetch()
        #expect(items.first?.text == "pinned one")
        #expect(items.count == 3)
    }

    @Test func deleteAllKeepsPinned() throws {
        let pinnedID = try #require(store.insertText("keep me"))
        store.setPinned(true, id: pinnedID)
        store.insertText("gone 1")
        store.insertText("gone 2")
        store.deleteAll(keepPinned: true)
        let items = store.fetch()
        #expect(items.count == 1)
        #expect(items.first?.text == "keep me")
    }

    // MARK: - 上限清理

    @Test func applyLimitEvictsOldest() {
        for i in 1...5 {
            store.insertText("item \(i)")
        }
        #expect(store.totalCount() == 5)
        store.applyLimit(3)
        #expect(store.totalCount() == 3)
        let texts = store.fetch().map(\.text!)
        #expect(texts.contains("item 5"))
        #expect(texts.contains("item 4"))
        #expect(texts.contains("item 3"))
        #expect(!texts.contains("item 1"))
        #expect(!texts.contains("item 2"))
    }

    @Test func applyLimitKeepsPinned() throws {
        store.insertText("old unpinned")
        let pinnedID = try #require(store.insertText("pinned oldest"))
        store.setPinned(true, id: pinnedID)
        for i in 3...5 {
            store.insertText("item \(i)")
        }
        #expect(store.totalCount() == 5)
        store.applyLimit(3)
        let items = store.fetch()
        #expect(items.count == 3)
        #expect(items.contains { $0.id == pinnedID && $0.pinned })
        #expect(items.contains { $0.text == "item 4" })
        #expect(items.contains { $0.text == "item 5" })
    }

    @Test func applyLimitNoopWhenUnder() {
        store.insertText("only one")
        store.applyLimit(500)
        #expect(store.totalCount() == 1)
    }

    // MARK: - 持久化

    @Test func persistenceAcrossReopen() throws {
        store.insertText("survive restart")
        let dbPath = tempDir.appendingPathComponent("history.sqlite").path
        #expect(FileManager.default.fileExists(atPath: dbPath))
        let reopened = try HistoryStore(directory: tempDir)
        #expect(reopened.fetch().first?.text == "survive restart")
    }
}
