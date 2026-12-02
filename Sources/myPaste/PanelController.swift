import AppKit
import SwiftUI
import myPasteCore

/// 面板专用 NSPanel:borderless + 可成为 key + 定位审计日志。
final class ClipPanel: NSPanel {

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    private static let logEnabled = true

    private func audit(_ what: String, _ rect: NSRect) {
        guard Self.logEnabled else { return }
        let stack = Thread.callStackSymbols.dropFirst(2).prefix(3)
            .map { ($0 as NSString).lastPathComponent }
            .joined(separator: " <- ")
        NSLog("myPaste panel-audit \(what) rect=\(Int(rect.origin.x)),\(Int(rect.origin.y)),\(Int(rect.width)),\(Int(rect.height)) from=\(stack)")
    }

    override func setFrameOrigin(_ origin: NSPoint) {
        audit("setFrameOrigin", NSRect(origin: origin, size: frame.size))
        super.setFrameOrigin(origin)
    }

    override func setFrame(_ windowFrame: NSRect, display flag: Bool) {
        audit("setFrame", windowFrame)
        super.setFrame(windowFrame, display: flag)
    }
}

/// 历史面板(NSPanel + SwiftUI 内容)的显示/隐藏与粘贴流程。
@MainActor
final class PanelController: NSObject {

    let panel: ClipPanel
    let viewModel: PanelViewModel

    private let store: HistoryStore
    private let monitor: ClipboardMonitor
    private var lastForeignApp: NSRunningApplication?
    private var appObserver: NSObjectProtocol?
    private var resignObserver: NSObjectProtocol?

    init(store: HistoryStore, monitor: ClipboardMonitor, settings: SettingsStore) {
        self.store = store
        self.monitor = monitor

        viewModel = PanelViewModel(store: store)

        panel = ClipPanel(
            contentRect: NSRect(x: 0, y: 0, width: 1440, height: 380),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.hasShadow = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = true
        panel.isMovableByWindowBackground = true
        panel.contentView = NSHostingView(rootView: HistoryPanelView(vm: viewModel))

        super.init()

        viewModel.onPasteItem = { [weak self] item in
            self?.paste(item)
        }
        viewModel.onHide = { [weak self] in
            self?.hide()
        }

        // App 失活时强制收起面板(兜底 hidesOnDeactivate):
        // 面板在激活失败/焦点被抢时会残留为"可见但无键鼠响应"的僵尸态。
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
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
        if let resignObserver {
            NotificationCenter.default.removeObserver(resignObserver)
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
        positionPanel() // orderFront 后再校准一次,防御性压掉任何重定位
        NSApp.activate(ignoringOtherApps: true)
        if let field = viewModel.field {
            panel.makeFirstResponder(field)
        }
    }

    func hide() {
        panel.orderOut(nil)
    }

    /// Paste 式底部条带:占满目标屏幕整宽、贴左贴底;高度约屏幕 35%(360~400pt)。
    /// 目标屏 = 鼠标(键盘焦点)所在屏;必须用 screen.frame 而非 visibleFrame——
    /// visibleFrame 含 Dock/菜单栏褶边(dock 竖排时 minX 内缩,会导致面板错位溢出)。
    private func positionPanel() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let screen else { return }
        let frame = screen.frame
        let height = CGFloat(min(400, max(360, Int(frame.height * 0.35))))
        NSLog("myPaste positionPanel screen=\(frame) rect=(\(frame.origin.x), \(frame.origin.y), \(frame.width), \(height))")
        panel.setFrame(
            NSRect(x: frame.origin.x, y: frame.origin.y, width: frame.width, height: height),
            display: true
        )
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
