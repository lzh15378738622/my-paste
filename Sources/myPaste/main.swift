import AppKit

// 菜单栏常驻 App:accessory 模式(无 Dock 图标;.app 内另有 LSUIElement 双保险)
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
