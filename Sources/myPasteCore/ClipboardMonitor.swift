import Foundation
import AppKit

/// 轮询 NSPasteboard.general.changeCount,记录新内容。
@MainActor
public final class ClipboardMonitor {

    public static let defaultInterval: TimeInterval = 0.4

    private let store: HistoryStore
    private let settings: SettingsStore
    private let pasteboard = NSPasteboard.general
    private var timer: Timer?
    private var lastChangeCount: Int

    public init(store: HistoryStore, settings: SettingsStore) {
        self.store = store
        self.settings = settings
        self.lastChangeCount = pasteboard.changeCount
    }

    public func start(interval: TimeInterval = ClipboardMonitor.defaultInterval) {
        stop()
        let t = Timer(timeInterval: max(0.1, interval), target: self,
                      selector: #selector(poll), userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// 自己写入剪贴板(用于粘贴)后调用,避免把自身写入当成新纪录。
    public func noteSelfWrite() {
        lastChangeCount = pasteboard.changeCount
    }

    @objc private func poll() {
        let count = pasteboard.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count
        capture()
    }

    private func capture() {
        let types = pasteboard.types ?? []

        // 密码管理器标记的隐藏内容,不记录
        if types.contains(NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) {
            return
        }

        // 来源 App:取当前前台应用;myPaste 自己(如面板内复制)不算来源
        let front = NSWorkspace.shared.frontmostApplication
        var sourceApp: String?
        var sourceBundleID: String?
        if let front, front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            sourceApp = front.localizedName
            sourceBundleID = front.bundleIdentifier
        }

        // 1. 图片
        if types.contains(.png) || types.contains(.tiff) {
            if let data = imagePNGData() {
                store.insertImage(pngData: data, sourceApp: sourceApp, sourceBundleID: sourceBundleID)
                store.applyLimit(settings.historyLimit)
                return
            }
        }

        // 2. 文件路径
        if types.contains(.fileURL) {
            if let urls = readFileURLs(), !urls.isEmpty {
                store.insertFiles(urls.map(\.path), sourceApp: sourceApp, sourceBundleID: sourceBundleID)
                store.applyLimit(settings.historyLimit)
                return
            }
        }

        // 3. 纯文本(含 URL)
        if let str = pasteboard.string(forType: .string) {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                store.insertText(str, sourceApp: sourceApp, sourceBundleID: sourceBundleID)
                store.applyLimit(settings.historyLimit)
            }
        }
    }

    private func imagePNGData() -> Data? {
        if let png = pasteboard.data(forType: .png) {
            return png
        }
        if let tiff = pasteboard.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            return png
        }
        return nil
    }

    private func readFileURLs() -> [URL]? {
        guard let objs = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [NSPasteboard.ReadingOptionKey.urlReadingFileURLsOnly: true]
        ) else { return nil }
        return (objs as? [URL])?.filter { !$0.path.isEmpty }
    }
}
