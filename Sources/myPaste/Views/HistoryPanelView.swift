import SwiftUI
import myPasteCore

struct HistoryPanelView: View {
    @ObservedObject var vm: PanelViewModel

    private static let timeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            SearchFieldView(vm: vm)
                .padding(10)

            Divider()

            if vm.items.isEmpty {
                Spacer()
                Text(vm.query.isEmpty ? "暂无记录\n复制点什么吧" : "没有匹配的结果")
                    .multilineTextAlignment(.center)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .padding()
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(vm.items) { item in
                                HistoryRow(
                                    item: item,
                                    isSelected: item.id == vm.selectedID,
                                    timeText: Self.timeFormatter.localizedString(
                                        for: item.createdAt, relativeTo: Date()
                                    ),
                                    thumbURL: vm.store.thumbURL(for: item)
                                )
                                .id(item.id)
                                .contentShape(Rectangle())
                                .onTapGesture(count: 2) {
                                    vm.onPasteItem?(item)
                                }
                                .onTapGesture {
                                    vm.select(item)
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
                        .padding(.vertical, 4)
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
                Text("↑↓ 选择 · ↩ 粘贴 · Esc 关闭")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(minWidth: 400, minHeight: 320)
    }
}

private struct HistoryRow: View {
    let item: ClipItem
    let isSelected: Bool
    let timeText: String
    let thumbURL: URL?

    var body: some View {
        HStack(spacing: 10) {
            icon
                .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.preview)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .truncationMode(.middle)

                HStack(spacing: 6) {
                    Text(item.kind.label)
                    Text(timeText)
                    if let app = item.sourceApp, !app.isEmpty {
                        Text("来自 \(app)")
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Spacer(minLength: 4)

            if item.pinned {
                Image(systemName: "pin.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isSelected ? Color.accentColor.opacity(0.22) : Color.clear)
        )
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private var icon: some View {
        if item.kind == .image, let thumbURL, let nsImage = NSImage(contentsOf: thumbURL) {
            Image(nsImage: nsImage)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 4))
        } else {
            Image(systemName: item.kind.systemImage)
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }
}
