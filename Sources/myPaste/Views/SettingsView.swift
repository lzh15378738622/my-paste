import SwiftUI
import myPasteCore

struct SettingsView: View {
    @ObservedObject private var settings = SettingsStore.shared
    @State private var recording = false
    @State private var recorderHint: String?
    @State private var confirmClear = false

    var body: some View {
        Form {
            Section("全局快捷键") {
                LabeledContent("当前快捷键") {
                    Text(settings.hotkeyDescription)
                        .font(.system(size: 16, weight: .medium))
                        .monospaced()
                }
                if recording {
                    HotkeyRecorder(
                        onCapture: { keyCode, modifiers, char in
                            settings.updateHotkey(keyCode: keyCode, modifiers: modifiers, char: char)
                            recording = false
                            recorderHint = nil
                        },
                        onCancel: {
                            recording = false
                        }
                    )
                    .frame(height: 40)
                } else {
                    Button("录制新快捷键…") {
                        recorderHint = nil
                        recording = true
                    }
                }
                if let hint = recorderHint {
                    Text(hint)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                Text("录制时按下新的组合键(需至少一个修饰键 ⌘/⌥/⌃/⇧),按 Esc 取消。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("历史") {
                Stepper(value: $settings.historyLimit, in: 50...10_000, step: 50) {
                    Text("历史上限:\(settings.historyLimit) 条")
                }
                Text("超出上限时自动清理最旧的记录,置顶的记录不会被清理。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("通用") {
                Toggle("登录时自动启动", isOn: $settings.launchAtLogin)
                if let err = settings.loginError {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("辅助功能权限(自动粘贴需要)") {
                if Paster.isAccessibilityTrusted {
                    Label("已授权 ✓", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    Label("未授权 —— 按回车后自动粘贴 ⌘V 需要此权限", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                Button("打开系统设置") {
                    Paster.openAccessibilitySettings()
                }
                Text("路径:系统设置 → 隐私与安全性 → 辅助功能 → 勾选 myPaste(首次授权后需重新打开 myPaste)。未授权时仍可正常记录历史,选中条目后内容会复制到剪贴板,手动 ⌘V 即可。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("数据") {
                LabeledContent("当前记录数") {
                    Text("\(AppContext.shared.store?.totalCount() ?? 0) 条")
                }
                Button("清空历史(保留置顶)", role: .destructive) {
                    confirmClear = true
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 540, minHeight: 600)
        .confirmationDialog(
            "确定清空所有未置顶的历史记录吗?",
            isPresented: $confirmClear,
            titleVisibility: .visible
        ) {
            Button("清空", role: .destructive) {
                AppContext.shared.store?.deleteAll(keepPinned: true)
            }
            Button("取消", role: .cancel) {}
        }
    }
}
