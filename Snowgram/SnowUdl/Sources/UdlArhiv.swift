import Foundation
import SnowStorage

public struct ArhivMsg: Codable, Equatable {
    public var id: Int32
    public var date: Int32
    public var outgoing: Bool
    public var author: String
    public var text: String
    public var mediaKind: String

    public init(id: Int32, date: Int32, outgoing: Bool, author: String, text: String, mediaKind: String) {
        self.id = id
        self.date = date
        self.outgoing = outgoing
        self.author = author
        self.text = text
        self.mediaKind = mediaKind
    }
}

public struct ArhivChat: Codable, Equatable {
    public var accountId: Int64
    public var peerId: Int64
    public var title: String
    public var archivedAt: Int32
    public var messages: [ArhivMsg]

    public init(accountId: Int64, peerId: Int64, title: String, archivedAt: Int32, messages: [ArhivMsg]) {
        self.accountId = accountId
        self.peerId = peerId
        self.title = title
        self.archivedAt = archivedAt
        self.messages = messages
    }
}

public enum UdlArhiv {
    public static let maxMessages = 2000
    public static let maxChats = 200

    private static let file = JSONFile<[ArhivChat]>(name: "chat_archive.json", fallback: [])

    public static func add(_ chat: ArhivChat) {
        if chat.messages.isEmpty { return }
        file.update { all in
            if let i = all.firstIndex(where: { $0.accountId == chat.accountId && $0.peerId == chat.peerId }) {
                var old = all[i]
                old.title = chat.title
                old.archivedAt = chat.archivedAt
                for m in chat.messages where !old.messages.contains(where: { $0.id == m.id }) {
                    old.messages.append(m)
                }
                old.messages.sort { $0.id < $1.id }
                if old.messages.count > maxMessages {
                    old.messages.removeFirst(old.messages.count - maxMessages)
                }
                all[i] = old
            } else {
                var new = chat
                new.messages.sort { $0.id < $1.id }
                all.append(new)
                if all.count > maxChats {
                    all.removeFirst(all.count - maxChats)
                }
            }
        }
    }

    public static func chats(acc: Int64?) -> [ArhivChat] {
        file.value.filter { acc == nil || $0.accountId == acc }.sorted { $0.archivedAt > $1.archivedAt }
    }

    public static func chat(acc: Int64, peer: Int64) -> ArhivChat? {
        file.value.first { $0.accountId == acc && $0.peerId == peer }
    }

    public static func remove(acc: Int64, peer: Int64) {
        file.update { $0.removeAll { $0.accountId == acc && $0.peerId == peer } }
    }
}
