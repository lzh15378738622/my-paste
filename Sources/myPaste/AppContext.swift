import Foundation
import myPasteCore

/// 简单的全局上下文,供 SwiftUI 视图访问共享对象。
@MainActor
final class AppContext {
    static let shared = AppContext()

    private(set) var store: HistoryStore?

    func configure(store: HistoryStore) {
        self.store = store
    }
}
