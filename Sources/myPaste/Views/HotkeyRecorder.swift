import AppKit
import SwiftUI

/// 快捷键录制控件:点击获得焦点后,按下组合键即回调。
struct HotkeyRecorder: NSViewRepresentable {
    var onCapture: (UInt32, NSEvent.ModifierFlags, String) -> Void
    var onCancel: () -> Void

    func makeNSView(context: Context) -> RecorderView {
        let view = RecorderView()
        view.onCapture = onCapture
        view.onCancel = onCancel
        return view
    }

    func updateNSView(_ nsView: RecorderView, context: Context) {
        nsView.onCapture = onCapture
        nsView.onCancel = onCancel
    }

    final class RecorderView: NSView {
        var onCapture: ((UInt32, NSEvent.ModifierFlags, String) -> Void)?
        var onCancel: (() -> Void)?

        override var acceptsFirstResponder: Bool { true }
        override var canBecomeKeyView: Bool { true }

        override func mouseDown(with event: NSEvent) {
            window?.makeFirstResponder(self)
        }

        override func keyDown(with event: NSEvent) {
            if event.keyCode == 53 { // Esc 取消
                onCancel?()
                return
            }
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let required: NSEvent.ModifierFlags = [.command, .option, .control, .shift]
            guard let char = event.charactersIgnoringModifiers,
                  !char.isEmpty,
                  char.unicodeScalars.allSatisfy({ !$0.properties.isWhitespace }),
                  !mods.intersection(required).isEmpty else {
                NSSound.beep()
                return
            }
            onCapture?(UInt32(event.keyCode), mods, char.uppercased())
        }

        override func draw(_ dirtyRect: NSRect) {
            NSColor.controlBackgroundColor.setFill()
            let bg = NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8)
            bg.fill()

            let border = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 8, yRadius: 8)
            border.lineWidth = 1.5
            border.setLineDash([4, 3], count: 2, phase: 0)
            let focused = window?.firstResponder == self
            (focused ? NSColor.controlAccentColor : NSColor.disabledControlTextColor).setStroke()
            border.stroke()

            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: paragraph,
            ]
            let text = "点击此处,然后按下新的组合键(Esc 取消)" as NSString
            let size = text.size(withAttributes: attrs)
            let textRect = NSRect(
                x: (bounds.width - size.width) / 2,
                y: (bounds.height - size.height) / 2,
                width: size.width,
                height: size.height
            )
            text.draw(in: textRect, withAttributes: attrs)
        }

        override var intrinsicContentSize: NSSize {
            NSSize(width: 360, height: 40)
        }
    }
}
