import AppKit
import SwiftUI
import myPasteCore

/// 搜索框:接管方向键 / 回车 / Esc,其余按键正常输入。
struct SearchFieldView: NSViewRepresentable {
    @ObservedObject var vm: PanelViewModel

    func makeNSView(context: Context) -> PanelSearchField {
        let field = PanelSearchField()
        field.placeholderString = "搜索历史…"
        field.bezelStyle = .roundedBezel
        field.font = NSFont.systemFont(ofSize: 14)
        field.drawsBackground = true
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
