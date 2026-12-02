import SwiftUI
import myPasteCore

/// Paste 风格历史面板:深色玻璃拟态,上方胶囊搜索框,下方横向卡片条带。
/// 面板占满屏幕整宽贴底;卡片右下角为操作区(hover 显示置顶/删除)。
struct HistoryPanelView: View {
    @ObservedObject var vm: PanelViewModel
    @State private var showClearConfirm = false
    @State private var hoverID: ClipItem.ID?

    static let cardWidth: CGFloat = 220
    static let cardSpacing: CGFloat = 10

    var body: some View {
        VStack(spacing: 0) {
            searchRow
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 10)

            Divider()
                .overlay(Color.white.opacity(0.07))

            if vm.items.isEmpty {
                emptyState
            } else {
                strip
            }

            Divider()
                .overlay(Color.white.opacity(0.07))

            footer
        }
        .background(
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Color.black.opacity(0.32)
            }
        )
        .environment(\.colorScheme, .dark)
        .onDisappear { hoverID = nil }
    }

    // MARK: - 搜索行

    private var searchRow: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.tertiary)
                SearchFieldView(vm: vm)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(Color.white.opacity(0.08)))
            .overlay(
                Capsule().strokeBorder(
                    vm.searchFocused ? Color.pasteTheme : Color.white.opacity(0.10),
                    lineWidth: 1
                )
            )
            .animation(.easeOut(duration: 0.15), value: vm.searchFocused)

            Button {
                showClearConfirm = true
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.borderless)
            .help("清空历史(保留置顶项)")
            .confirmationDialog(
                "清空所有未置顶的历史记录?",
                isPresented: $showClearConfirm,
                titleVisibility: .visible
            ) {
                Button("清空(保留置顶)", role: .destructive) {
                    vm.clearUnpinned()
                }
                Button("取消", role: .cancel) {}
            }
        }
    }

    // MARK: - 卡片条带

    private var strip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: true) {
                LazyHStack(spacing: Self.cardSpacing) {
                    ForEach(vm.items) { item in
                        card(for: item)
                            .id(item.id)
                    }
                }
                .padding(12)
            }
            .onChange(of: vm.selectedID) { newID in
                if let newID {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        proxy.scrollTo(newID, anchor: .center)
                    }
                }
            }
        }
    }

    private func card(for item: ClipItem) -> some View {
        let isHovered = hoverID == item.id
        return ClipCard(
            item: item,
            isSelected: item.id == vm.selectedID,
            timeText: Self.relativeTime(item.createdAt),
            thumbURL: vm.store.thumbURL(for: item)
        )
        .scaleEffect(isHovered ? 1.025 : 1)
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: hoverID)
        // 点击层(单击选中 / 双击粘贴)
        .overlay(
            RowClickHandler(
                onSelect: { vm.select(item) },
                onPaste: { vm.onPasteItem?(item) }
            )
        )
        // 右下角操作区:hover 显示 置顶+删除;置顶项有持久标识
        .overlay(alignment: .bottomTrailing) {
            if isHovered {
                HStack(spacing: 0) {
                    CardPinButton(pinned: item.pinned) {
                        vm.togglePin(item)
                    }
                    .frame(width: 24, height: 22)
                    CardDeleteButton {
                        vm.delete(item)
                    }
                    .frame(width: 24, height: 22)
                }
                .background(Capsule().fill(Color.black.opacity(0.50)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                .padding(.trailing, 6)
                .padding(.bottom, 6)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else if item.pinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.pasteTheme)
                    .padding(.trailing, 8)
                    .padding(.bottom, 8)
            }
        }
        .onHover { hover in
            withAnimation(.easeInOut(duration: 0.12)) {
                if hover {
                    hoverID = item.id
                } else if hoverID == item.id {
                    hoverID = nil
                }
            }
        }
        .contextMenu {
            Button {
                vm.onPasteItem?(item)
            } label: {
                Label("粘贴到前台 App", systemImage: "arrow.down.doc")
            }
            Button {
                vm.togglePin(item)
            } label: {
                Label(
                    item.pinned ? "取消置顶" : "置顶",
                    systemImage: item.pinned ? "pin.slash" : "pin"
                )
            }
            Button(role: .destructive) {
                vm.delete(item)
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    // MARK: - 空态 / 页脚

    private var emptyState: some View {
        HStack {
            Spacer()
            VStack(spacing: 6) {
                Image(systemName: vm.query.isEmpty ? "clipboard" : "magnifyingglass")
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(.tertiary)
                Text(vm.query.isEmpty ? "暂无记录,复制点什么吧" : "没有匹配的结果")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footer: some View {
        HStack {
            Text("\(vm.items.count) 条记录")
                .monospacedDigit()
            Spacer()
            Text("←→ 选择 · ↩ 粘贴 · ⌫ 删除 · Esc 关闭")
        }
        .font(.system(size: 10))
        .foregroundStyle(.tertiary)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
    }

    /// 相对时间:刚刚 / N分钟前 / N小时前 / 昨天 HH:mm / M月d日 HH:mm
    static func relativeTime(_ date: Date, now: Date = Date()) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "刚刚" }
        if seconds < 3600 { return "\(Int(seconds / 60))分钟前" }
        if seconds < 86_400 { return "\(Int(seconds / 3600))小时前" }
        if seconds < 172_800 { return timeHM.string(from: date) }
        return dateMDHM.string(from: date)
    }

    private static let timeHM: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "昨天 HH:mm"
        return f
    }()

    private static let dateMDHM: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "M月d日 HH:mm"
        return f
    }()
}

/// 单个历史条目卡片:统一 220pt 宽,顶部来源行、固定高正文区(3 行省略)、底部类型行。
/// emoji/超短内容居中限尺寸;任何内容不允许硬截半字。
/// 右下角操作区由父视图叠加(hover 按钮需要位于点击层 NSView 之上)。
private struct ClipCard: View {
    let item: ClipItem
    let isSelected: Bool
    let timeText: String
    let thumbURL: URL?

    static let radius: CGFloat = 14
    static let bodyHeight: CGFloat = 74   // 3 行 × 13pt 行高 + 余量

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            sourceRow

            contentArea
                .frame(height: Self.bodyHeight)
                .frame(maxWidth: .infinity)

            kindRow

            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(width: HistoryPanelView.cardWidth, alignment: .leading)
        .frame(maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
                .fill(isSelected ? Color.pasteTheme.opacity(0.20) : Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
                .strokeBorder(strokeColor, lineWidth: isSelected ? 1.5 : 1)
        )
    }

    private var strokeColor: Color {
        if isSelected { return .pasteTheme }
        return Color.white.opacity(0.09)
    }

    /// emoji / 超短内容(≤3 字符)按大字居中展示,其余统一 3 行省略
    private var isShortEmojiLike: Bool {
        item.kind == .text && item.preview.count <= 3
    }

    private var sourceRow: some View {
        HStack(spacing: 4) {
            if let icon = Self.appIcon(for: item.sourceBundleID) {
                Image(nsImage: icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 14, height: 14)
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            }
            Text(item.sourceApp.flatMap { $0.isEmpty ? nil : $0 } ?? "—")
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Text(timeText)
                .lineLimit(1)
                .fixedSize()
                .monospacedDigit()
        }
        .font(.system(size: 10))
        .foregroundStyle(.tertiary)
        .help(item.sourceApp ?? "")
    }

    private var kindRow: some View {
        HStack(spacing: 4) {
            Image(systemName: item.kind.systemImage)
                .font(.system(size: 9))
            Text(item.kind.label)
                .lineLimit(1)
            Spacer()
        }
        .font(.system(size: 10))
        .foregroundStyle(.tertiary)
    }

    @ViewBuilder
    private var contentArea: some View {
        switch item.kind {
        case .image:
            HStack {
                Spacer()
                if let thumbURL, let nsImage = NSImage(contentsOf: thumbURL) {
                    Image(nsImage: nsImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxHeight: Self.bodyHeight)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    Image(systemName: "photo")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
        case .text, .url:
            if isShortEmojiLike {
                // emoji / 超短内容:居中大字,限制 28pt,不撑爆卡片
                Text(item.preview)
                    .font(.system(size: 28))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // 长文本:统一 3 行 + 尾部省略号;fixedSize 让 Text 在给定宽度内自然换行
                Text(item.preview)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        case .files:
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                Text(item.preview)
                    .font(.system(size: 13))
                    .lineLimit(2)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// 按 bundle id 取 App 图标(带缓存)。
    private static let iconCache = NSCache<NSString, NSImage>()

    static func appIcon(for bundleID: String?) -> NSImage? {
        guard let bundleID, !bundleID.isEmpty else { return nil }
        if let cached = iconCache.object(forKey: bundleID as NSString) {
            return cached
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
              let icon = NSWorkspace.shared.icon(forFile: url.path) as NSImage? else {
            return nil
        }
        icon.size = NSSize(width: 28, height: 28)
        iconCache.setObject(icon, forKey: bundleID as NSString)
        return icon
    }
}
