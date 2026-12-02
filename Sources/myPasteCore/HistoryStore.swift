import Foundation
import AppKit
import CryptoKit

/// 本地历史存储:SQLite 存元数据与文本,图片存文件。
/// 线程约定:主线程使用(App 场景);单元测试中串行调用。
public final class HistoryStore {

    public let rootDirectory: URL
    private let db: SQLDatabase
    private let attachmentsURL: URL

    public init(directory: URL? = nil) throws {
        let fm = FileManager.default
        let root: URL
        if let directory {
            root = directory
        } else {
            let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            root = support.appendingPathComponent("myPaste", isDirectory: true)
        }
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        rootDirectory = root
        attachmentsURL = root.appendingPathComponent("attachments", isDirectory: true)
        try fm.createDirectory(at: attachmentsURL, withIntermediateDirectories: true)
        db = try SQLDatabase(path: root.appendingPathComponent("history.sqlite").path)
        try migrate()
    }

    private func migrate() throws {
        try db.execute("""
        PRAGMA journal_mode=WAL;
        CREATE TABLE IF NOT EXISTS items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            kind TEXT NOT NULL,
            text TEXT,
            attachment_path TEXT,
            file_paths TEXT,
            pinned INTEGER NOT NULL DEFAULT 0,
            content_hash TEXT NOT NULL UNIQUE,
            source_app TEXT,
            created_at REAL NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_items_created ON items(created_at DESC);
        CREATE INDEX IF NOT EXISTS idx_items_hash ON items(content_hash);
        """)
        // 增量迁移:旧库补 source_bundle_id 列
        let cols = try db.prepare("PRAGMA table_info(items)")
        var hasBundle = false
        while try cols.step() {
            if cols.text(1) == "source_bundle_id" { hasBundle = true }
        }
        if !hasBundle {
            try db.execute("ALTER TABLE items ADD COLUMN source_bundle_id TEXT")
        }
    }

    // MARK: - Hash

    public static func hash(of text: String) -> String {
        hash(of: Data(text.utf8))
    }

    public static func hash(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public static func isProbablyURL(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count <= 2048, !t.contains(" ") else { return false }
        guard let url = URL(string: t) else { return false }
        if let scheme = url.scheme?.lowercased() {
            return scheme == "http" || scheme == "https"
        }
        return t.hasPrefix("www.")
    }

    // MARK: - 插入(带去重:相同内容顶到最前)

    @discardableResult
    public func insertText(_ text: String, sourceApp: String? = nil, sourceBundleID: String? = nil) -> Int64? {
        let kind: ClipKind = Self.isProbablyURL(text) ? .url : .text
        return upsert(kind: kind, text: text, attachmentPath: nil, filePaths: nil,
                      hash: Self.hash(of: text), sourceApp: sourceApp,
                      sourceBundleID: sourceBundleID)?.id
    }

    @discardableResult
    public func insertImage(pngData: Data, sourceApp: String? = nil, sourceBundleID: String? = nil) -> Int64? {
        let name = UUID().uuidString + ".png"
        let fileURL = attachmentsURL.appendingPathComponent(name)
        do {
            try pngData.write(to: fileURL, options: .atomic)
        } catch {
            NSLog("myPaste: 写入图片附件失败 \(error)")
            return nil
        }
        writeThumbnail(from: pngData, baseName: name)
        let result = upsert(kind: .image, text: nil,
                            attachmentPath: "attachments/\(name)",
                            filePaths: nil,
                            hash: Self.hash(of: pngData),
                            sourceApp: sourceApp,
                            sourceBundleID: sourceBundleID)
        if let result, !result.isNew {
            // 已有相同图片,清掉刚写的冗余文件
            try? FileManager.default.removeItem(at: fileURL)
            try? FileManager.default.removeItem(at: thumbURL(baseName: name))
        }
        return result?.id
    }

    @discardableResult
    public func insertFiles(_ paths: [String], sourceApp: String? = nil, sourceBundleID: String? = nil) -> Int64? {
        guard !paths.isEmpty else { return nil }
        let preview = paths.joined(separator: "\n")
        let jsonData = (try? JSONEncoder().encode(paths)) ?? Data("[]".utf8)
        guard let json = String(data: jsonData, encoding: .utf8) else { return nil }
        return upsert(kind: .files, text: preview, attachmentPath: nil,
                      filePaths: json, hash: Self.hash(of: preview),
                      sourceApp: sourceApp, sourceBundleID: sourceBundleID)?.id
    }

    private func upsert(kind: ClipKind, text: String?, attachmentPath: String?,
                        filePaths: String?, hash: String, sourceApp: String?,
                        sourceBundleID: String?)
        -> (id: Int64, isNew: Bool)? {
        do {
            if let existing = try selectID(byHash: hash) {
                try bumpStatement(existing)
                notifyChange()
                return (existing, false)
            }
            let stmt = try db.prepare("""
            INSERT INTO items (kind, text, attachment_path, file_paths, pinned, content_hash, source_app, source_bundle_id, created_at)
            VALUES (?, ?, ?, ?, 0, ?, ?, ?, ?)
            """)
            stmt.bind(1, text: kind.rawValue)
            stmt.bind(2, text: text)
            stmt.bind(3, text: attachmentPath)
            stmt.bind(4, text: filePaths)
            stmt.bind(5, text: hash)
            stmt.bind(6, text: sourceApp)
            stmt.bind(7, text: sourceBundleID)
            stmt.bind(8, double: Date().timeIntervalSince1970)
            try stmt.step()
            let id = db.lastInsertRowID
            notifyChange()
            return (id, true)
        } catch {
            NSLog("myPaste: 插入失败 \(error)")
            return nil
        }
    }

    private func selectID(byHash hash: String) throws -> Int64? {
        let stmt = try db.prepare("SELECT id FROM items WHERE content_hash = ?")
        stmt.bind(1, text: hash)
        if try stmt.step() { return stmt.int64(0) }
        return nil
    }

    // MARK: - 查询

    public func fetch(matching query: String = "", limit: Int = 1000) -> [ClipItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var sql = "SELECT * FROM items"
        var pattern: String?
        if !q.isEmpty {
            sql += " WHERE (lower(ifnull(text, '')) LIKE ? ESCAPE '\\' OR lower(ifnull(file_paths, '')) LIKE ? ESCAPE '\\')"
            pattern = "%" + Self.escapeLike(q) + "%"
        }
        sql += " ORDER BY pinned DESC, created_at DESC, id DESC LIMIT \(max(0, limit))"
        do {
            let stmt = try db.prepare(sql)
            if let pattern {
                stmt.bind(1, text: pattern)
                stmt.bind(2, text: pattern)
            }
            var results: [ClipItem] = []
            while try stmt.step() {
                results.append(Self.item(from: stmt))
            }
            return results
        } catch {
            NSLog("myPaste: 查询失败 \(error)")
            return []
        }
    }

    public func item(id: Int64) -> ClipItem? {
        do {
            let stmt = try db.prepare("SELECT * FROM items WHERE id = ?")
            stmt.bind(1, int: id)
            if try stmt.step() { return Self.item(from: stmt) }
            return nil
        } catch {
            NSLog("myPaste: 查询失败 \(error)")
            return nil
        }
    }

    private static func item(from stmt: SQLStatement) -> ClipItem {
        var filePaths: [String]?
        if let json = stmt.text(4), let data = json.data(using: .utf8) {
            filePaths = try? JSONDecoder().decode([String].self, from: data)
        }
        return ClipItem(
            id: stmt.int64(0),
            kind: ClipKind(rawValue: stmt.text(1) ?? "") ?? .text,
            text: stmt.text(2),
            attachmentPath: stmt.text(3),
            filePaths: filePaths,
            pinned: stmt.int64(5) != 0,
            contentHash: stmt.text(6) ?? "",
            sourceApp: stmt.text(7),
            sourceBundleID: stmt.text(9),
            createdAt: Date(timeIntervalSince1970: stmt.double(8))
        )
    }

    static func escapeLike(_ s: String) -> String {
        var out = ""
        for ch in s {
            switch ch {
            case "\\", "%", "_": out.append("\\")
            default: break
            }
            out.append(ch)
        }
        return out
    }

    // MARK: - 修改

    public func bump(_ id: Int64) {
        do {
            try bumpStatement(id)
            notifyChange()
        } catch {
            NSLog("myPaste: bump 失败 \(error)")
        }
    }

    private func bumpStatement(_ id: Int64) throws {
        let stmt = try db.prepare("UPDATE items SET created_at = ? WHERE id = ?")
        stmt.bind(1, double: Date().timeIntervalSince1970)
        stmt.bind(2, int: id)
        try stmt.step()
    }

    public func setPinned(_ pinned: Bool, id: Int64) {
        do {
            let stmt = try db.prepare("UPDATE items SET pinned = ? WHERE id = ?")
            stmt.bind(1, int: pinned ? 1 : 0)
            stmt.bind(2, int: id)
            try stmt.step()
            notifyChange()
        } catch {
            NSLog("myPaste: 置顶失败 \(error)")
        }
    }

    public func togglePin(_ id: Int64) {
        let current = item(id: id)?.pinned ?? false
        setPinned(!current, id: id)
    }

    public func delete(_ id: Int64) {
        if let it = item(id: id) {
            removeAttachmentFiles(of: it)
        }
        do {
            let stmt = try db.prepare("DELETE FROM items WHERE id = ?")
            stmt.bind(1, int: id)
            try stmt.step()
            notifyChange()
        } catch {
            NSLog("myPaste: 删除失败 \(error)")
        }
    }

    /// 清空历史。keepPinned 为 true 时保留置顶条目。
    public func deleteAll(keepPinned: Bool) {
        do {
            let stmt = try db.prepare("SELECT * FROM items")
            while try stmt.step() {
                let it = Self.item(from: stmt)
                if keepPinned && it.pinned { continue }
                removeAttachmentFiles(of: it)
            }
            if keepPinned {
                try db.execute("DELETE FROM items WHERE pinned = 0")
            } else {
                try db.execute("DELETE FROM items")
            }
            notifyChange()
        } catch {
            NSLog("myPaste: 清空失败 \(error)")
        }
    }

    /// 限制总条数(置顶不删),超出部分从最旧的未置顶条目开始清理。
    public func applyLimit(_ maxItems: Int) {
        let count = totalCount()
        guard count > maxItems else { return }
        let overflow = count - maxItems
        do {
            let stmt = try db.prepare("""
            SELECT id, attachment_path FROM items WHERE pinned = 0
            ORDER BY created_at ASC, id ASC LIMIT ?
            """)
            stmt.bind(1, int: Int64(overflow))
            var victimIDs: [Int64] = []
            while try stmt.step() {
                let id = stmt.int64(0)
                victimIDs.append(id)
                if let rel = stmt.text(1) {
                    let base = (rel as NSString).lastPathComponent
                    try? FileManager.default.removeItem(at: attachmentsURL.appendingPathComponent(base))
                    try? FileManager.default.removeItem(at: thumbURL(baseName: base))
                }
            }
            let del = try db.prepare("DELETE FROM items WHERE id = ?")
            for id in victimIDs {
                del.reset()
                del.bind(1, int: id)
                try del.step()
            }
            if !victimIDs.isEmpty { notifyChange() }
        } catch {
            NSLog("myPaste: 上限清理失败 \(error)")
        }
    }

    public func totalCount() -> Int {
        do {
            let stmt = try db.prepare("SELECT COUNT(*) FROM items")
            if try stmt.step() { return Int(stmt.int64(0)) }
        } catch {
            NSLog("myPaste: 计数失败 \(error)")
        }
        return 0
    }

    // MARK: - 附件

    public func url(forAttachment relativePath: String) -> URL {
        rootDirectory.appendingPathComponent(relativePath)
    }

    public func thumbURL(for item: ClipItem) -> URL? {
        guard let rel = item.attachmentPath else { return nil }
        let base = (rel as NSString).lastPathComponent
        return thumbURL(baseName: base)
    }

    private func thumbURL(baseName: String) -> URL {
        let name = (baseName as NSString).deletingPathExtension + ".thumb.png"
        return attachmentsURL.appendingPathComponent(name)
    }

    private func writeThumbnail(from data: Data, baseName: String) {
        guard let image = NSImage(data: data) else { return }
        let size = image.size
        guard size.width > 0, size.height > 0 else { return }
        let maxDim: CGFloat = 160
        let scale = min(1, maxDim / max(size.width, size.height))
        let newSize = NSSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        guard newSize.width >= 1, newSize.height >= 1 else { return }
        let thumb = NSImage(size: newSize)
        thumb.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(origin: .zero, size: newSize))
        thumb.unlockFocus()
        guard let tiff = thumb.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: thumbURL(baseName: baseName), options: .atomic)
    }

    private func removeAttachmentFiles(of item: ClipItem) {
        guard let rel = item.attachmentPath else { return }
        let base = (rel as NSString).lastPathComponent
        try? FileManager.default.removeItem(at: attachmentsURL.appendingPathComponent(base))
        try? FileManager.default.removeItem(at: thumbURL(baseName: base))
    }

    private func notifyChange() {
        NotificationCenter.default.post(name: .myPasteHistoryDidChange, object: nil)
    }
}
