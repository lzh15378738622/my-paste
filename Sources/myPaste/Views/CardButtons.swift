import AppKit
import SwiftUI

// 卡片右下角操作按钮:纯图标(白色 SF Symbol 线条风格),悬停时仅有
// 轻微圆角淡色背景,无底色胶囊/描边/阴影。
// 必须用 NSButton representable:面板里的点击层 RowClickHandler 是真实
// NSView,物理上浮在 SwiftUI 内容之上,SwiftUI Button 收不到点击。

// 主题色(选中/置顶标识共用,克制不花哨)
extension Color {
    static let pasteTheme = Color(red: 0.37, green: 0.51, blue: 0.98)
    static let pasteThemeDeep = Color(red: 0.55, green: 0.38, blue: 0.96)
}

// MARK: - 悬停淡色背景容器

/// 包住 NSButton 的小容器:mouseEntered/Exited 切换极淡的圆角背景。
final class IconHoverContainer: NSView {

    let button: NSButton
    private var trackingArea: NSTrackingArea?

    init(button: NSButton) {
        self.button = button
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 5
        addSubview(button)
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: leadingAnchor),
            button.trailingAnchor.constraint(equalTo: trailingAnchor),
            button.topAnchor.constraint(equalTo: topAnchor),
            button.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        layer?.backgroundColor = NSColor.white.withAlphaComponent(0.14).cgColor
    }

    override func mouseExited(with event: NSEvent) {
        layer?.backgroundColor = NSColor.clear.cgColor
    }
}

// MARK: - 删除按钮

struct CardDeleteButton: NSViewRepresentable {

    let onDelete: () -> Void

    func makeNSView(context: Context) -> IconHoverContainer {
        let button = NSButton(title: "", target: context.coordinator, action: #selector(Coordinator.clicked))
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        button.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "删除此条")?
            .withSymbolConfiguration(config)
        button.toolTip = "删除此条"
        configure(button)
        context.coordinator.onDelete = onDelete
        return IconHoverContainer(button: button)
    }

    func updateNSView(_ nsView: IconHoverContainer, context: Context) {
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

// MARK: - 置顶按钮

struct CardPinButton: NSViewRepresentable {

    let pinned: Bool
    let onToggle: () -> Void

    func makeNSView(context: Context) -> IconHoverContainer {
        let button = NSButton(title: "", target: context.coordinator, action: #selector(Coordinator.clicked))
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        button.image = NSImage(systemSymbolName: "pin", accessibilityDescription: "置顶")?
            .withSymbolConfiguration(config)
        button.toolTip = "置顶"
        configure(button)
        context.coordinator.onToggle = onToggle
        context.coordinator.pinned = pinned
        return IconHoverContainer(button: button)
    }

    func updateNSView(_ nsView: IconHoverContainer, context: Context) {
        context.coordinator.onToggle = onToggle
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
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
    button.imageScaling = .scaleProportionallyDown
    button.focusRingType = .none
    // 白色图标:深色卡片上最干净
    button.contentTintColor = NSColor.white.withAlphaComponent(0.85)
    button.bezelStyle = .inline
}
