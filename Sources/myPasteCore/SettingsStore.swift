import Foundation
import AppKit
import ServiceManagement

public extension Notification.Name {
    static let myPasteHotkeyChanged = Notification.Name("myPasteHotkeyChanged")
}

/// 应用设置(UserDefaults 持久化)。
@MainActor
public final class SettingsStore: ObservableObject {

    public static let shared = SettingsStore()

    private enum Key {
        static let hotkeyCode = "hotkeyCode"
        static let hotkeyModifiers = "hotkeyModifiersRaw"
        static let hotkeyChar = "hotkeyChar"
        static let historyLimit = "historyLimit"
    }

    //@Published var launchAtLogin 用普通存储 + 手动刷新,见下
    @Published public var hotkeyCode: UInt32 {
        didSet { defaults.set(Int(hotkeyCode), forKey: Key.hotkeyCode); postHotkeyChanged() }
    }
    @Published public var hotkeyModifiersRaw: UInt {
        didSet { defaults.set(Int(hotkeyModifiersRaw), forKey: Key.hotkeyModifiers); postHotkeyChanged() }
    }
    @Published public var hotkeyChar: String {
        didSet { defaults.set(hotkeyChar, forKey: Key.hotkeyChar); postHotkeyChanged() }
    }
    @Published public var historyLimit: Int {
        didSet {
            let clamped = min(10_000, max(50, historyLimit))
            if clamped != historyLimit { historyLimit = clamped; return }
            defaults.set(historyLimit, forKey: Key.historyLimit)
        }
    }
    @Published public var launchAtLogin: Bool {
        didSet { syncLaunchAtLogin() }
    }
    @Published public var loginError: String?

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let d = defaults
        var code = UInt32(d.integer(forKey: Key.hotkeyCode))
        var mods = UInt(d.integer(forKey: Key.hotkeyModifiers))
        var char = d.string(forKey: Key.hotkeyChar) ?? ""
        // 默认 ⌘⇧V
        if code == 0 || char.isEmpty {
            code = 9
            mods = NSEvent.ModifierFlags([.command, .shift]).rawValue
            char = "V"
        }
        hotkeyCode = code
        hotkeyModifiersRaw = mods
        hotkeyChar = char
        historyLimit = d.object(forKey: Key.historyLimit) as? Int ?? 500
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    public var hotkeyModifiers: NSEvent.ModifierFlags {
        get { NSEvent.ModifierFlags(rawValue: hotkeyModifiersRaw) }
        set { hotkeyModifiersRaw = newValue.rawValue }
    }

    public var hotkeyDescription: String {
        var s = ""
        let m = hotkeyModifiers
        if m.contains(.control) { s += "⌃" }
        if m.contains(.option) { s += "⌥" }
        if m.contains(.shift) { s += "⇧" }
        if m.contains(.command) { s += "⌘" }
        return s + hotkeyChar
    }

    public func updateHotkey(keyCode: UInt32, modifiers: NSEvent.ModifierFlags, char: String) {
        hotkeyCode = keyCode
        hotkeyModifiers = modifiers
        hotkeyChar = char
    }

    private func postHotkeyChanged() {
        NotificationCenter.default.post(name: .myPasteHotkeyChanged, object: nil)
    }

    private func syncLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if launchAtLogin {
                if service.status != .enabled {
                    try service.register()
                }
            } else {
                if service.status == .enabled {
                    try service.unregister()
                }
            }
            loginError = nil
        } catch {
            loginError = "设置开机自启失败:\(error.localizedDescription)(需以 .app 方式运行)"
            NSLog("myPaste: SMAppService 错误 \(error)")
        }
    }
}
