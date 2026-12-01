import AppKit
import SwiftUI
import myPasteCore

/// 历史面板(NSPanel + SwiftUI 内容)的显示/隐藏与粘贴流程。
@MainActor
final class PanelController: NSObject {

    let panel: NSPanel
    let viewModel: PanelViewModel

    private let store: HistoryStore
    private let monitor: ClipboardMonitor
    private var lastForeignApp: NSRunningApplication?
    private var appObserver: NSObjectProtocol?

    init(store: HistoryStore, monitor: ClipboardMonitor, settings: SettingsStore) {
        self.store = store
        self.monitor = monitor

        viewModel = PanelViewModel(store: store)

        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 208),
            styleMask: [.titled, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = true
        panel.isMovableByWindowBackground = true
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.contentView = NSHostingView(rootView: HistoryPanelView(vm: viewModel))

        super.init()

        viewModel.onPasteItem = { [weak self] item in
            self?.paste(item)
        }
        viewModel.onHide = { [weak self] in
            self?.hide()
        }

        // 记录最近使用的外部 App,作为粘贴目标。
        // 注意:workspace 通知必须监听 NSWorkspace.shared.notificationCenter,
        // 注册在默认 NotificationCenter 上永远收不到(此前粘贴目标因此一直是 nil)。
        let wsCenter = NSWorkspace.shared.notificationCenter
        appObserver = wsCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            if app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                self?.lastForeignApp = app
            }
        }
    }

    deinit {
        if let appObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(appObserver)
        }
    }

    // MARK: - 显示 / 隐藏

    func toggle() {
        panel.isVisible ? hide() : show()
    }

    func show() {
        guard !panel.isVisible else { return }
        // 唤出面板时快照当前前台 App 作为粘贴目标(热键场景 = 用户所在的 App)。
        // 仅靠激活通知不够:目标 App 在 myPaste 启动前就是前台时不会有激活事件。
        if let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            lastForeignApp = front
        }
        viewModel.prepare()
        positionPanel()
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if let field = viewModel.field {
            panel.makeFirstResponder(field)
        }
    }

    func hide() {
        panel.orderOut(nil)
    }

    /// Paste 式底部条带:屏幕底部居中,宽度随条目数自适应(有上限)。
    private func positionPanel() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame

        let card = HistoryPanelView.cardWidth + HistoryPanelView.cardSpacing
        let count = CGFloat(viewModel.items.count)
        var width = count * card + HistoryPanelView.cardSpacing + 2 * 8
        if viewModel.items.isEmpty { width = 360 }
        width = max(360, min(width, visible.width * 0.9))

        let height = panel.frame.height
        let x = visible.midX - width / 2
        let y = visible.minY + 14
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }

    // MARK: - 粘贴流程

    func paste(_ item: ClipItem) {
        guard let id = item.id else { return }
        NSLog("myPaste paste: id=\(id) kind=\(item.kind.rawValue) pinned=\(item.pinned)")
        store.bump(id)
        Paster.write(item, store: store)
        monitor.noteSelfWrite()

        let target = lastForeignApp
        panel.orderOut(nil)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            self.activateTargetAndPaste(target)
        }
    }

    /// 激活目标 App,等它真正成为前台后再发 ⌘V。
    /// 固定延迟在目标 App 启动/切换慢时会丢按键,这里轮询等待(最多 2 秒)。
    private func activateTargetAndPaste(_ target: NSRunningApplication?) {
        guard let target, !target.isTerminated else {
            NSLog("myPaste paste: 无目标 App,直接发送 ⌘V")
            sendVIfTrusted()
            return
        }
        if #available(macOS 14.0, *) {
            target.activate()
        } else {
            target.activate(options: [.activateIgnoringOtherApps])
        }
        let targetPID = target.processIdentifier
        var waited: TimeInterval = 0
        Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
            let isFront = frontPID == targetPID
            if isFront || waited >= 2.0 {
                timer.invalidate()
                NSLog("myPaste paste: 目标就绪 front=\(frontPID.map(String.init) ?? "nil") waited=\(String(format: "%.2f", waited))")
                self.sendVIfTrusted()
            }
            waited += 0.05
        }
    }

    private func sendVIfTrusted() {
        if Paster.isAccessibilityTrusted {
            Paster.sendCommandV()
            NSLog("myPaste paste: ⌘V 已发送")
        } else {
            NSLog("myPaste paste: 辅助功能未授权,仅写入剪贴板")
            showAccessibilityAlert()
        }
    }

    private func showAccessibilityAlert() {
        let alert = NSAlert()
        alert.messageText = "需要辅助功能权限才能自动粘贴"
        alert.informativeText = "内容已复制到剪贴板,可手动按 ⌘V 粘贴。\n如需自动粘贴,请到 系统设置 → 隐私与安全性 → 辅助功能 中勾选 myPaste。"
        alert.addButton(withTitle: "打开系统设置")
        alert.addButton(withTitle: "稍后")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            Paster.openAccessibilitySettings()
        }
    }
}
