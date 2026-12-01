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

    /// 把条目内容写入系统剪贴板。
    public static func write(_ item: ClipItem, store: HistoryStore) {
        let pb = NSPasteboard.general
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
