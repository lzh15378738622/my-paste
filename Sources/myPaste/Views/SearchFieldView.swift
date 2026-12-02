import AppKit
import SwiftUI
import myPasteCore

/// 搜索框:接管方向键 / 回车 / Esc,其余按键正常输入。
struct SearchFieldView: NSViewRepresentable {
    @ObservedObject var vm: PanelViewModel

    func makeNSView(context: Context) -> PanelSearchField {
        let field = PanelSearchField()
        field.placeholderString = "搜索历史…"
        // 无边框透明:胶囊外壳由 SwiftUI 绘制
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = NSFont.systemFont(ofSize: 13)
        field.textColor = NSColor.labelColor
        field.placeholderAttributedString = NSAttributedString(
            string: "搜索历史…",
            attributes: [
                .font: NSFont.systemFont(ofSize: 13),
                .foregroundColor: NSColor.placeholderTextColor,
            ]
        )
        field.delegate = context.coordinator
        field.onArrowUp = { [weak vm] in vm?.move(-1) }
        field.onArrowDown = { [weak vm] in vm?.move(1) }
        field.onEnter = { [weak vm] in vm?.pasteSelected() }
        field.onEsc = { [weak vm] in vm?.onHide?() }
        vm.field = field
        return field
    }

    func updateNSView(_ nsView: PanelSearchField, context: Context) {
        if nsView.stringValue != vm.query {
            nsView.stringValue = vm.query
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(vm: vm)
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        weak var vm: PanelViewModel?

        init(vm: PanelViewModel) {
            self.vm = vm
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            vm?.query = field.stringValue
        }

        func controlTextDidBeginEditing(_ obj: Notification) {
            vm?.searchFocused = true
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            vm?.searchFocused = false
        }

        /// 关键:NSTextField 的键盘事件实际由窗口共享的 field editor(NSTextView)处理,
        /// keyDown 不会经过 PanelSearchField,必须在这里接管命令选择器:
        /// ←→ 移动高亮(横向条带),↑↓ 翻页,回车粘贴,Esc 关闭 —— 打字仍正常进入搜索框。
        func control(
            _ control: NSControl,
            textView: NSTextView,
            doCommandBy commandSelector: Selector
        ) -> Bool {
            switch commandSelector {
            case #selector(NSResponder.moveLeft(_:)):
                vm?.move(-1)
                return true
            case #selector(NSResponder.moveRight(_:)):
                vm?.move(1)
                return true
            case #selector(NSResponder.moveUp(_:)):
                vm?.move(-5)
                return true
            case #selector(NSResponder.moveDown(_:)):
                vm?.move(5)
                return true
            case #selector(NSResponder.insertNewline(_:)):
                vm?.pasteSelected()
                return true
            case #selector(NSResponder.deleteBackward(_:)):
                // 搜索词为空时 ⌫ 删除选中的卡片;有文字时正常退格
                if vm?.query.isEmpty == true {
                    vm?.deleteSelected()
                    return true
                }
                return false
            case #selector(NSResponder.cancelOperation(_:)), Selector("cancel:"):
                vm?.onHide?()
                return true
            default:
                return false
            }
        }
    }
}

final class PanelSearchField: NSTextField {
    var onArrowUp: (() -> Void)?
    var onArrowDown: (() -> Void)?
    var onEnter: (() -> Void)?
    var onEsc: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 126: // ↑
            onArrowUp?()
            return
        case 125: // ↓
            onArrowDown?()
            return
        case 36: // Return
            onEnter?()
            return
        case 53: // Esc
            onEsc?()
            return
        default:
            super.keyDown(with: event)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            DispatchQueue.main.async { [weak self] in
                if let self, self.window != nil {
                    self.window?.makeFirstResponder(self)
                }
            }
        }
    }
}
