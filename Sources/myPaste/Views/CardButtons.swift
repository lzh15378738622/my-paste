import AppKit
import SwiftUI

// 卡片右下角操作按钮。必须用 NSButton representable:面板里的点击层
// RowClickHandler 是真实 NSView,物理上浮在 SwiftUI 内容之上,SwiftUI
// Button 收不到点击;representable 之间保持 modifier 顺序,后加的在上面。

// 主题色(选中/置顶共用,克制不花哨)
extension Color {
    static let pasteTheme = Color(red: 0.37, green: 0.51, blue: 0.98)
    static let pasteThemeDeep = Color(red: 0.55, green: 0.38, blue: 0.96)
}

struct CardDeleteButton: NSViewRepresentable {

    let onDelete: () -> Void

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(title: "", target: context.coordinator, action: #selector(Coordinator.clicked))
        if let image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "删除此条") {
            button.image = image
        } else {
            button.title = "×"
        }
        configure(button)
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

struct CardPinButton: NSViewRepresentable {

    let pinned: Bool
    let onToggle: () -> Void

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(title: "", target: context.coordinator, action: #selector(Coordinator.clicked))
        context.coordinator.onToggle = onToggle
        context.coordinator.pinned = pinned
        configure(button)
        applyIcon(button, pinned: pinned)
        return button
    }

    func updateNSView(_ nsView: NSButton, context: Context) {
        context.coordinator.onToggle = onToggle
        if context.coordinator.pinned != pinned {
            context.coordinator.pinned = pinned
            applyIcon(nsView, pinned: pinned)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    private func applyIcon(_ button: NSButton, pinned: Bool) {
        let name = pinned ? "pin.slash" : "pin"
        button.image = NSImage(systemSymbolName: name, accessibilityDescription: pinned ? "取消置顶" : "置顶")
        button.toolTip = pinned ? "取消置顶" : "置顶"
    }

    final class Coordinator: NSObject {
        var onToggle: (() -> Void)?
        var pinned = false

        @objc func clicked() {
            onToggle?()
        }
    }
}

private func configure(_ button: NSButton) {
    button.isBordered = false
    button.font = NSFont.systemFont(ofSize: 11, weight: .medium)
    button.imageScaling = .scaleProportionallyUpOrDown
    button.focusRingType = .none
    button.contentTintColor = NSColor.labelColor.withAlphaComponent(0.75)
    button.bezelStyle = .inline
}
