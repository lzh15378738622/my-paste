import AppKit
import SwiftUI

/// 卡片 hover 删除按钮。必须用 NSButton representable:面板里的点击层
/// RowClickHandler 是真实 NSView,物理上浮在 SwiftUI 内容之上,SwiftUI
/// Button 收不到点击;representable 之间保持 modifier 顺序,后加的在上面。
struct CardDeleteButton: NSViewRepresentable {

    let onDelete: () -> Void

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(title: "", target: context.coordinator, action: #selector(Coordinator.clicked))
        if let image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "删除此条") {
            button.image = image
        } else {
            button.title = "×"
        }
        button.isBordered = false
        button.font = NSFont.systemFont(ofSize: 14)
        button.imageScaling = .scaleProportionallyUpOrDown
        button.focusRingType = .none
        button.toolTip = "删除此条"
        button.contentTintColor = NSColor.secondaryLabelColor
        context.coordinator.onDelete = onDelete
        return button
    }

    func updateNSView(_ nsView: NSButton, context: Context) {
        context.coordinator.onDelete = onDelete
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator: NSObject {
        var onDelete: (() -> Void)?

        @objc func clicked() {
            onDelete?()
        }
    }
}
