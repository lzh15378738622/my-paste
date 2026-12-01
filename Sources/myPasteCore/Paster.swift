import Foundation
import AppKit
import ApplicationServices
import CoreGraphics

/// 把历史条目写回剪贴板,并(在辅助功能权限允许时)模拟 ⌘V 粘贴到前台 App。
public enum Paster {

    public static var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    public static func openAccessibilitySettings() {
        let urls = [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility",
        ]
        for s in urls {
            if let u = URL(string: s) {
                NSWorkspace.shared.open(u)
                return
            }
        }
    }

    /// 把条目内容写入系统剪贴板(带读回校验与一次重试)。
    public static func write(_ item: ClipItem, store: HistoryStore) {
        let pb = NSPasteboard.general
        for attempt in 1...2 {
            pb.clearContents()
            switch item.kind {
            case .text, .url:
                pb.setString(item.text ?? "", forType: .string)
            case .files:
                let urls = (item.filePaths ?? []).map { URL(fileURLWithPath: $0) as NSURL }
                if !urls.isEmpty {
                    pb.writeObjects(urls)
                }
            case .image:
                if let rel = item.attachmentPath {
                    let url = store.url(forAttachment: rel)
                    if let image = NSImage(contentsOf: url) {
                        pb.writeObjects([image])
                    }
                }
            }
            if writeVerified(item, on: pb) {
                NSLog("myPaste pasteboard write ok (attempt \(attempt), kind=\(item.kind.rawValue))")
                return
            }
            NSLog("myPaste pasteboard write 校验失败 (attempt \(attempt), kind=\(item.kind.rawValue))")
        }
    }

    private static func writeVerified(_ item: ClipItem, on pb: NSPasteboard) -> Bool {
        guard let types = pb.pasteboardItems?.first?.types, !types.isEmpty else {
            return false
        }
        switch item.kind {
        case .text, .url:
            return pb.string(forType: .string) == item.text
        case .files:
            let urls = (item.filePaths ?? []).map { URL(fileURLWithPath: $0) as NSURL }
            let read = (pb.readObjects(forClasses: [NSURL.self],
                                       options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
            return !urls.isEmpty && read.map(\.path) == urls.map(\.path)
        case .image:
            return types.contains(.png) || types.contains(.tiff)
        }
    }

    /// 模拟按下 ⌘V(需要辅助功能权限)。
    public static func sendCommandV() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let keyV: CGKeyCode = 9
        let flags = CGEventFlags.maskCommand
        if let down = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: true) {
            down.flags = flags
            down.post(tap: .cgAnnotatedSessionEventTap)
        }
        if let up = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: false) {
            up.flags = flags
            up.post(tap: .cgAnnotatedSessionEventTap)
        }
    }
}
