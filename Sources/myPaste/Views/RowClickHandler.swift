import AppKit
import SwiftUI

/// 确定性的单击/双击处理:SwiftUI 的 onTapGesture(count:1/2) 组合在 macOS 上不可靠,
/// 用 AppKit mouseUp 的 clickCount 判定。右键转发给父视图,保住 SwiftUI contextMenu。
struct RowClickHandler: NSViewRepresentable {

    let onSelect: () -> Void
    let onPaste: () -> Void

    func makeNSView(context: Context) -> ClickView {
        let view = ClickView()
        view.onSelect = onSelect
        view.onPaste = onPaste
        return view
    }

    func updateNSView(_ nsView: ClickView, context: Context) {
        nsView.onSelect = onSelect
        nsView.onPaste = onPaste
    }

    final class ClickView: NSView {
        var onSelect: (() -> Void)?
        var onPaste: (() -> Void)?

        /// 关键:面板开了 isMovableByWindowBackground,NSView 默认允许"点背景拖窗口",
        /// 点击会被拖拽机制吞掉、mouseDown 永远不进来。必须显式拒绝。
        override var mouseDownCanMoveWindow: Bool { false }

        override func mouseUp(with event: NSEvent) {
            if event.clickCount >= 2 {
                onPaste?()
            } else {
                onSelect?()
            }
        }

        override func rightMouseDown(with event: NSEvent) {
            // 转发给父视图,让 SwiftUI 的 contextMenu 正常弹出
            superview?.rightMouseDown(with: event)
        }
    }
}
