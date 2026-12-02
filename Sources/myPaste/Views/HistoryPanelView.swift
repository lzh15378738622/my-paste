import SwiftUI
import myPasteCore

/// Paste 风格历史面板:上方搜索框,下方横向条带(左右滚动,卡片式条目)。
struct HistoryPanelView: View {
    @ObservedObject var vm: PanelViewModel
    @State private var showClearConfirm = false
    @State private var hoverID: ClipItem.ID?

    static let cardWidth: CGFloat = 150
    static let cardSpacing: CGFloat = 8

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                SearchFieldView(vm: vm)
                Button {
                    showClearConfirm = true
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(.secondary)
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
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            Divider()

            if vm.items.isEmpty {
                HStack {
                    Spacer()
                    Text(vm.query.isEmpty ? "暂无记录,复制点什么吧" : "没有匹配的结果")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: true) {
                        LazyHStack(spacing: Self.cardSpacing) {
                            ForEach(vm.items) { item in
                                ClipCard(
                                    item: item,
                                    isSelected: item.id == vm.selectedID,
                                    timeText: Self.relativeTime(item.createdAt),
                                    thumbURL: vm.store.thumbURL(for: item)
                                )
                                .id(item.id)
                                .overlay(
                                    RowClickHandler(
                                        onSelect: { vm.select(item) },
                                        onPaste: { vm.onPasteItem?(item) }
                                    )
                                )
                                .overlay(alignment: .topTrailing) {
                                    // hover 出现的单卡删除按钮(representable,确保可点击)
                                    if hoverID == item.id {
                                        CardDeleteButton {
                                            vm.delete(item)
                                        }
                                        .frame(width: 18, height: 18)
                                        .padding(4)
                                    }
                                }
                                .onHover { hover in
                                    withAnimation(.easeInOut(duration: 0.1)) {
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
                        }
                        .padding(8)
                    }
                    .onChange(of: vm.selectedID) { newID in
                        if let newID {
                            proxy.scrollTo(newID, anchor: .center)
                        }
                    }
                }
            }

            Divider()

            HStack {
                Text("\(vm.items.count) 条记录")
                Spacer()
                Text("←→ 选择 · ↩ 粘贴 · ⌫ 删除 · Esc 关闭")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onDisappear { hoverID = nil }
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

/// 单个历史条目卡片:顶部来源 App + 时间,中部内容,底部类型。
private struct ClipCard: View {
    let item: ClipItem
    let isSelected: Bool
    let timeText: String
    let thumbURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // 顶部:来源 App 图标 + 名称 + 时间
            HStack(spacing: 4) {
                if let icon = Self.appIcon(for: item.sourceBundleID) {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 14, height: 14)
                }
                Text(item.sourceApp.flatMap { $0.isEmpty ? nil : $0 } ?? "—")
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 2)
                Text(timeText)
                    .lineLimit(1)
                    .fixedSize()
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .help(item.sourceApp ?? "")

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .overlay(alignment: .topLeading) {
                    if item.pinned {
                        // 置顶角标放左上,给右上角的 hover 删除按钮让位
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.orange)
                            .padding(3)
                    }
                }

            HStack(spacing: 4) {
                Image(systemName: item.kind.systemImage)
                    .font(.system(size: 9))
                Text(item.kind.label)
                    .lineLimit(1)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(8)
        .frame(width: HistoryPanelView.cardWidth)
        .frame(maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isSelected ? Color.accentColor.opacity(0.20) : Color(nsColor: .quaternaryLabelColor).opacity(0.35))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 1.5)
        )
    }

    @ViewBuilder
    private var content: some View {
        switch item.kind {
        case .image:
            HStack {
                Spacer()
                if let thumbURL, let nsImage = NSImage(contentsOf: thumbURL) {
                    Image(nsImage: nsImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                } else {
                    Image(systemName: "photo")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.vertical, 4)
        case .text, .url:
            Text(item.preview)
                .font(.system(size: 11))
                .lineLimit(8)
                .truncationMode(.tail)
        case .files:
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "doc.on.doc")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Text(item.preview)
                    .font(.system(size: 11))
                    .lineLimit(6)
                    .truncationMode(.middle)
            }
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
