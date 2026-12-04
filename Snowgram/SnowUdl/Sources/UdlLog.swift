import Foundation
import SnowStorage

public struct UdlEntry: Codable, Equatable {
    public var accountId: Int64
    public var peerId: Int64
    public var messageId: Int32
    public var authorId: Int64
    public var author: String
    public var text: String
    public var mediaKind: String
    public var date: Int32
    public var deletedAt: Int32
    public var chatTitle: String?
    public var chatIsBroadcast: Bool?

    public init(accountId: Int64, peerId: Int64, messageId: Int32, authorId: Int64, author: String, text: String, mediaKind: String, date: Int32, deletedAt: Int32, chatTitle: String? = nil, chatIsBroadcast: Bool? = nil) {
        self.accountId = accountId
        self.peerId = peerId
        self.messageId = messageId
        self.authorId = authorId
        self.author = author
        self.text = text
        self.mediaKind = mediaKind
        self.date = date
        self.deletedAt = deletedAt
        self.chatTitle = chatTitle
        self.chatIsBroadcast = chatIsBroadcast
    }
}

public enum UdlLog {
    public static let maxEntries = 3000

    private static let file = JSONFile<[UdlEntry]>(name: "deleted_log.json", fallback: [])

    public static var onDeleted: (([UdlEntry]) -> Void)?

    public static func append(_ entries: [UdlEntry]) {
        if entries.isEmpty { return }
        file.update { all in
            for entry in entries where !all.contains(where: { $0.accountId == entry.accountId && $0.peerId == entry.peerId && $0.messageId == entry.messageId }) {
                all.append(entry)
            }
            if all.count > maxEntries {
                all.removeFirst(all.count - maxEntries)
            }
        }
    }

    public static func entries(acc: Int64?, peer: Int64?) -> [UdlEntry] {
        file.value.reversed().filter { (acc == nil || $0.accountId == acc) && (peer == nil || $0.peerId == peer) }
    }

    public static func clear(acc: Int64?, peer: Int64?) {
        file.update { all in
            all.removeAll { (acc == nil || $0.accountId == acc) && (peer == nil || $0.peerId == peer) }
        }
    }
}
