import AppKit
import myPasteCore

/// 面板视图模型:查询、选中、键盘导航。
@MainActor
final class PanelViewModel: ObservableObject {

    @Published var query = "" {
        didSet { reload() }
    }
    @Published private(set) var items: [ClipItem] = []
    @Published var selectedID: ClipItem.ID?
    /// 搜索框焦点状态(驱动胶囊描边)
    @Published var searchFocused = false

    /// 搜索输入框(用于成为 first responder)
    weak var field: NSTextField?

    var onPasteItem: ((ClipItem) -> Void)?
    var onHide: (() -> Void)?

    let store: HistoryStore
    private var observer: NSObjectProtocol?

    init(store: HistoryStore) {
        self.store = store
        observer = NotificationCenter.default.addObserver(
            forName: .myPasteHistoryDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            self?.reload()
        }
        reload()
    }

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// 每次面板唤出时调用:清空搜索、重置选中。
    func prepare() {
        query = ""
        reload()
        selectedID = items.first?.id
    }

    func reload() {
        items = store.fetch(matching: query)
        if let selectedID, items.contains(where: { $0.id == selectedID }) { return }
        selectedID = items.first?.id
    }

    // MARK: - 键盘导航

    func move(_ delta: Int) {
        guard !items.isEmpty else { return }
        let index = items.firstIndex(where: { $0.id == selectedID }) ?? 0
        let next = min(max(index + delta, 0), items.count - 1)
        selectedID = items[next].id
    }

    func select(_ item: ClipItem) {
        selectedID = item.id
    }

    func pasteSelected() {
        guard let sel = selectedID,
              let item = items.first(where: { $0.id == sel }) else { return }
        onPasteItem?(item)
    }

    // MARK: - 行操作

    func togglePin(_ item: ClipItem) {
        guard let id = item.id else { return }
        store.togglePin(id)
    }

    func delete(_ item: ClipItem) {
        guard let id = item.id else { return }
        store.delete(id)
    }

    /// ⌫ 删除当前选中的卡片
    func deleteSelected() {
        guard let sel = selectedID,
              let item = items.first(where: { $0.id == sel }) else { return }
        delete(item)
    }

    /// 清空未置顶历史(清空按钮;置顶项保留)
    func clearUnpinned() {
        store.deleteAll(keepPinned: true)
    }
}
