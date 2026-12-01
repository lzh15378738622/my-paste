import Foundation
import AppKit
import Carbon.HIToolbox

/// 全局快捷键(Carbon RegisterEventHotKey,无需辅助功能权限)。
public final class HotkeyManager {

    public static let shared = HotkeyManager()

    private static var eventHandler: EventHandlerRef?
    private var hotKeyRef: EventHotKeyRef?

    /// 按下快捷键时回调(主线程)。
    public var onHotKey: (() -> Void)?

    private init() {
        install()
    }

    deinit {
        unregister()
    }

    private func install() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let callback: EventHandlerUPP = { _, _, userData in
            guard let userData else { return noErr }
            let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { manager.onHotKey?() }
            return noErr
        }
        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &Self.eventHandler
        )
    }

    /// 注册快捷键。carbonModifiers 由 NSEvent.ModifierFlags 转换而来。
    public func register(keyCode: UInt32, carbonModifiers: UInt32) {
        unregister()
        let hotKeyID = EventHotKeyID(signature: OSType(0x4D505354), id: 1) // 'MPST'
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode,
            carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr {
            hotKeyRef = ref
        } else {
            NSLog("myPaste: 注册快捷键失败 status=\(status)")
        }
    }

    public func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
    }
}

public extension NSEvent.ModifierFlags {
    /// 转为 Carbon 修饰键掩码(cmdKey/optionKey/controlKey/shiftKey)。
    var carbonMask: UInt32 {
        var mask: UInt32 = 0
        if contains(.command) { mask |= UInt32(cmdKey) }
        if contains(.option) { mask |= UInt32(optionKey) }
        if contains(.control) { mask |= UInt32(controlKey) }
        if contains(.shift) { mask |= UInt32(shiftKey) }
        return mask
    }
}
