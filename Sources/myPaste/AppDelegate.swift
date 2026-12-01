import AppKit
import SwiftUI
import myPasteCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private let settings = SettingsStore.shared
    private var store: HistoryStore!
    private var monitor: ClipboardMonitor!
    private var panelController: PanelController!
    private var settingsWindowController: NSWindowController?
    private var statusItem: NSStatusItem?
    private var hotkeyObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            store = try HistoryStore()
        } catch {
            let alert = NSAlert()
            alert.messageText = "myPaste 无法初始化本地数据存储"
            alert.informativeText = error.localizedDescription
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        AppContext.shared.configure(store: store)

        monitor = ClipboardMonitor(store: store, settings: settings)
        monitor.start()

        panelController = PanelController(store: store, monitor: monitor, settings: settings)

        setupStatusItem()

        HotkeyManager.shared.onHotKey = { [weak self] in
            self?.panelController.toggle()
        }
        registerCurrentHotkey()

        hotkeyObserver = NotificationCenter.default.addObserver(
            forName: .myPasteHotkeyChanged, object: nil, queue: .main
        ) { [weak self] _ in
            self?.registerCurrentHotkey()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotkeyManager.shared.unregister()
    }

    private func registerCurrentHotkey() {
        HotkeyManager.shared.register(
            keyCode: settings.hotkeyCode,
            carbonModifiers: settings.hotkeyModifiers.carbonMask
        )
    }

    // MARK: - 菜单栏

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "clipboard", accessibilityDescription: "myPaste")

        let menu = NSMenu()

        let openItem = NSMenuItem(title: "打开历史", action: #selector(openHistory), keyEquivalent: "v")
        openItem.keyEquivalentModifierMask = [.command, .shift]
        openItem.target = self
        menu.addItem(openItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "设置…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 myPaste", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quitItem.target = NSApp
        menu.addItem(quitItem)

        item.menu = menu
        statusItem = item
    }

    @objc private func openHistory() {
        panelController.show()
    }

    @objc private func openSettings() {
        if settingsWindowController == nil {
            let viewController = NSHostingController(rootView: SettingsView())
            let window = NSWindow(contentViewController: viewController)
            window.title = "myPaste 设置"
            window.styleMask.insert(.closable)
            window.setContentSize(NSSize(width: 540, height: 560))
            window.isReleasedWhenClosed = false
            window.center()
            let controller = NSWindowController(window: window)
            settingsWindowController = controller
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindowController?.showWindow(nil)
        settingsWindowController?.window?.makeKeyAndOrderFront(nil)
    }
}
