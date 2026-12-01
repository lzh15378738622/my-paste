import SwiftUI
import myPasteCore

/// Paste 风格历史面板:上方搜索框,下方横向条带(左右滚动,卡片式条目)。
struct HistoryPanelView: View {
    @ObservedObject var vm: PanelViewModel

    static let cardWidth: CGFloat = 132
    static let cardSpacing: CGFloat = 8

    private static let timeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            SearchFieldView(vm: vm)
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
                .frame(maxWidth: .infinity, minHeight: 64)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: true) {
                        LazyHStack(spacing: Self.cardSpacing) {
                            ForEach(vm.items) { item in
                                ClipCard(
                                    item: item,
                                    isSelected: item.id == vm.selectedID,
                                    timeText: Self.timeFormatter.localizedString(
                                        for: item.createdAt, relativeTo: Date()
                                    ),
                                    thumbURL: vm.store.thumbURL(for: item)
                                )
                                .id(item.id)
                                .overlay(
                                    RowClickHandler(
                                        onSelect: { vm.select(item) },
                                        onPaste: { vm.onPasteItem?(item) }
                                    )
                                )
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
                Text("←→ 选择 · ↩ 粘贴 · Esc 关闭")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(minWidth: 360, minHeight: 188)
    }
}

/// 单个历史条目卡片。
private struct ClipCard: View {
    let item: ClipItem
    let isSelected: Bool
    let timeText: String
    let thumbURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .overlay(alignment: .topTrailing) {
                    if item.pinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.orange)
                            .padding(3)
                    }
                }

            HStack(spacing: 4) {
                Image(systemName: item.kind.systemImage)
                    .font(.system(size: 9))
                Text("\(item.kind.label) · \(timeText)")
                    .lineLimit(1)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(8)
        .frame(width: HistoryPanelView.cardWidth, height: 104)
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
                        .frame(maxHeight: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                } else {
                    Image(systemName: "photo")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.top, 6)
        case .text, .url:
            Text(item.preview)
                .font(.system(size: 11))
                .lineLimit(4)
                .truncationMode(.tail)
        case .files:
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "doc.on.doc")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Text(item.preview)
                    .font(.system(size: 11))
                    .lineLimit(3)
                    .truncationMode(.middle)
            }
        }
    }
}
