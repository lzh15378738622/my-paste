import Foundation
import AppKit
import myPasteCore

// 自包含测试运行器:本机 CLT(无 Xcode)既没有 XCTest,Swift Testing 的运行器也无法工作,
// 因此用这个可执行目标跑存储层单元测试(swift run myPasteTestRunner)。
// Tests/myPasteTests/ 里保留了等价的 Swift Testing 版本,装了完整工具链的机器可用 swift test 运行。

private var passed = 0
private var failed = 0
private var currentTest = ""

struct TestFailure: Error { let message: String }

func fail(_ message: String, file: StaticString = #fileID, line: UInt = #line) throws -> Never {
    throw TestFailure(message: "\(message) (\(file):\(line))")
}

func expect(_ condition: Bool, _ label: String = "",
            file: StaticString = #fileID, line: UInt = #line) throws {
    guard condition else {
        throw TestFailure(message: "expect 失败\(label.isEmpty ? "" : ": \(label)") (\(file):\(line))")
    }
}

func runTest(_ name: String, _ body: () throws -> Void) {
    currentTest = name
    do {
        try body()
        passed += 1
        print("✔ \(name)")
    } catch {
        failed += 1
        print("✘ \(name)\n    \(error)")
    }
}

func makeTempStore() throws -> (HistoryStore, URL) {
    let dir = URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent("mypaste-runner-\(UUID().uuidString)", isDirectory: true)
    return (try HistoryStore(directory: dir), dir)
}

func makePNG(size: Int = 4) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.setColor(NSColor(calibratedRed: 1, green: 0, blue: 0, alpha: 1), atX: 0, y: 0)
    return rep.representation(using: .png, properties: [:])!
}

// MARK: - 测试用例

var tempDirs: [URL] = []
defer { tempDirs.forEach { try? FileManager.default.removeItem(at: $0) } }

runTest("插入与查询文本") {
    let (store, dir) = try makeTempStore(); tempDirs.append(dir)
    let id = store.insertText("Hello 世界")
    try expect(id != nil)
    let items = store.fetch()
    try expect(items.count == 1)
    try expect(items.first?.text == "Hello 世界")
    try expect(items.first?.kind == .text)
}

runTest("来源 App 与 bundle id 存取往返") {
    let (store, dir) = try makeTempStore(); tempDirs.append(dir)
    let id = store.insertText("from safari", sourceApp: "Safari", sourceBundleID: "com.apple.Safari")!
    let item = store.item(id: id)!
    try expect(item.sourceApp == "Safari", "sourceApp")
    try expect(item.sourceBundleID == "com.apple.Safari", "sourceBundleID")
    // 不传来源时为 nil(旧记录兼容:显示为"—")
    let id2 = store.insertText("no source")!
    try expect(store.item(id: id2)?.sourceApp == nil, "旧记录 sourceApp 应为 nil")
    try expect(store.item(id: id2)?.sourceBundleID == nil, "旧记录 sourceBundleID 应为 nil")
}

runTest("URL 识别") {
    let (store, dir) = try makeTempStore(); tempDirs.append(dir)
    store.insertText("https://apple.com/x?a=1")
    store.insertText("hello world")
    let items = store.fetch()
    try expect(items.first?.kind == .text)
    try expect(items.last?.kind == .url)
}

runTest("文件类型往返与搜索") {
    let (store, dir) = try makeTempStore(); tempDirs.append(dir)
    store.insertFiles(["/tmp/a 目录/b.txt", "/tmp/c.png"])
    let items = store.fetch()
    try expect(items.count == 1)
    try expect(items.first?.kind == .files)
    try expect(items.first?.filePaths == ["/tmp/a 目录/b.txt", "/tmp/c.png"])
    try expect(store.fetch(matching: "b.txt").count == 1)
}

runTest("删除条目时一并删除附件文件") {
    let (store, dir) = try makeTempStore(); tempDirs.append(dir)
    let id = store.insertImage(pngData: makePNG())
    try expect(id != nil)
    let item = store.item(id: id!)
    try expect(item != nil)
    let fileURL = store.url(forAttachment: item!.attachmentPath!)
    try expect(FileManager.default.fileExists(atPath: fileURL.path))
    store.delete(id!)
    try expect(store.item(id: id!) == nil)
    try expect(!FileManager.default.fileExists(atPath: fileURL.path))
}

runTest("删除条目时一并删除缩略图") {
    let (store, dir) = try makeTempStore(); tempDirs.append(dir)
    let id = store.insertImage(pngData: makePNG())!
    let item = store.item(id: id)!
    let thumbURL = store.thumbURL(for: item)!
    try expect(FileManager.default.fileExists(atPath: thumbURL.path), "缩略图应已生成")
    store.delete(id)
    try expect(!FileManager.default.fileExists(atPath: thumbURL.path), "删除后缩略图应一并清理")
}

runTest("搜索大小写不敏感") {
    let (store, dir) = try makeTempStore(); tempDirs.append(dir)
    store.insertText("Hello World")
    store.insertText("Swift 语言")
    try expect(store.fetch(matching: "hello").count == 1)
    try expect(store.fetch(matching: "WORLD").count == 1)
    try expect(store.fetch(matching: "语言").count == 1)
    try expect(store.fetch(matching: "zzz").count == 0)
}

runTest("重复内容置顶而非重复插入") {
    let (store, dir) = try makeTempStore(); tempDirs.append(dir)
    store.insertText("duplicate me")
    let oldItem = store.fetch().first!
    store.insertText("duplicate me")
    try expect(store.fetch().count == 1)
    try expect(store.fetch().first!.createdAt > oldItem.createdAt)
}

runTest("置顶开关") {
    let (store, dir) = try makeTempStore(); tempDirs.append(dir)
    let id = store.insertText("pin me")!
    try expect(store.item(id: id)?.pinned == false)
    store.togglePin(id)
    try expect(store.item(id: id)?.pinned == true)
    store.togglePin(id)
    try expect(store.item(id: id)?.pinned == false)
}

runTest("置顶条目排在最前") {
    let (store, dir) = try makeTempStore(); tempDirs.append(dir)
    store.insertText("first")
    let id = store.insertText("pinned one")!
    store.setPinned(true, id: id)
    store.insertText("last")
    let items = store.fetch()
    try expect(items.first?.text == "pinned one")
    try expect(items.count == 3)
}

runTest("清空历史保留置顶") {
    let (store, dir) = try makeTempStore(); tempDirs.append(dir)
    let pinnedID = store.insertText("keep me")!
    store.setPinned(true, id: pinnedID)
    store.insertText("gone 1")
    store.insertText("gone 2")
    store.deleteAll(keepPinned: true)
    let items = store.fetch()
    try expect(items.count == 1)
    try expect(items.first?.text == "keep me")
}

runTest("上限清理淘汰最旧") {
    let (store, dir) = try makeTempStore(); tempDirs.append(dir)
    for i in 1...5 { store.insertText("item \(i)") }
    try expect(store.totalCount() == 5)
    store.applyLimit(3)
    try expect(store.totalCount() == 3)
    let texts = store.fetch().map(\.text!)
    try expect(texts.contains("item 5"))
    try expect(texts.contains("item 4"))
    try expect(texts.contains("item 3"))
    try expect(!texts.contains("item 1"))
    try expect(!texts.contains("item 2"))
}

runTest("上限清理不删置顶") {
    let (store, dir) = try makeTempStore(); tempDirs.append(dir)
    store.insertText("old unpinned")
    let pinnedID = store.insertText("pinned oldest")!
    store.setPinned(true, id: pinnedID)
    for i in 3...5 { store.insertText("item \(i)") }
    try expect(store.totalCount() == 5)
    store.applyLimit(3)
    let items = store.fetch()
    try expect(items.count == 3)
    try expect(items.contains { $0.id == pinnedID && $0.pinned })
    try expect(items.contains { $0.text == "item 4" })
    try expect(items.contains { $0.text == "item 5" })
}

runTest("未超上限时不清理") {
    let (store, dir) = try makeTempStore(); tempDirs.append(dir)
    store.insertText("only one")
    store.applyLimit(500)
    try expect(store.totalCount() == 1)
}

runTest("重启后历史仍在") {
    let (store, dir) = try makeTempStore(); tempDirs.append(dir)
    store.insertText("survive restart")
    let dbPath = dir.appendingPathComponent("history.sqlite").path
    try expect(FileManager.default.fileExists(atPath: dbPath))
    let reopened = try HistoryStore(directory: dir)
    try expect(reopened.fetch().first?.text == "survive restart")
}

// MARK: - 汇总

print("\n通过 \(passed) 个,失败 \(failed) 个")
exit(failed == 0 ? 0 : 1)
