import Foundation

/// 剪贴板条目的类型。
public enum ClipKind: String, Codable, CaseIterable {
    case text
    case url
    case image
    case files

    public var label: String {
        switch self {
        case .text: return "文本"
        case .url: return "链接"
        case .image: return "图片"
        case .files: return "文件"
        }
    }

    public var systemImage: String {
        switch self {
        case .text: return "doc.plaintext"
        case .url: return "link"
        case .image: return "photo"
        case .files: return "doc.on.doc"
        }
    }
}

/// 一条历史记录。
public struct ClipItem: Identifiable, Hashable, Codable {
    public var id: Int64?
    public let kind: ClipKind
    /// 文本内容(text/url),或文件路径预览(files)
    public let text: String?
    /// 图片附件的相对路径(相对 store 根目录)
    public let attachmentPath: String?
    /// 文件路径列表(files)
    public let filePaths: [String]?
    public var pinned: Bool
    public let contentHash: String
    public let sourceApp: String?
    /// 来源 App 的 bundle identifier(用于取图标)
    public let sourceBundleID: String?
    public let createdAt: Date

    public init(
        id: Int64?,
        kind: ClipKind,
        text: String? = nil,
        attachmentPath: String? = nil,
        filePaths: [String]? = nil,
        pinned: Bool = false,
        contentHash: String = "",
        sourceApp: String? = nil,
        sourceBundleID: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.attachmentPath = attachmentPath
        self.filePaths = filePaths
        self.pinned = pinned
        self.contentHash = contentHash
        self.sourceApp = sourceApp
        self.sourceBundleID = sourceBundleID
        self.createdAt = createdAt
    }

    /// 单行预览文本。
    public var preview: String {
        switch kind {
        case .text, .url:
            return (text ?? "")
                .replacingOccurrences(of: "\r\n", with: " ")
                .replacingOccurrences(of: "\n", with: " ⏎ ")
                .replacingOccurrences(of: "\t", with: " ")
        case .files:
            let names = (filePaths ?? []).map { ($0 as NSString).lastPathComponent }
            return names.isEmpty ? "文件" : names.joined(separator: ", ")
        case .image:
            return "图片"
        }
    }
}

public extension Notification.Name {
    static let myPasteHistoryDidChange = Notification.Name("myPasteHistoryDidChange")
}
