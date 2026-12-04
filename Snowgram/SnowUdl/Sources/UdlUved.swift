import Foundation
import UserNotifications
import SnowSettings
import SnowStrings

public enum UdlUved {
    public static var accMuted: (Int64) -> Bool = { _ in false }
    public static var peerHidden: (_ acc: Int64, _ peer: Int64) -> Bool = { _, _ in false }
    public static var peerLocked: (Int64) -> Bool = { _ in false }
    public static var localName: (Int64) -> String? = { _ in nil }

    private static func media(_ kind: String) -> String {
        switch kind {
        case "photo": return L("udl.photo")
        case "voice": return L("udl.voiceMessage")
        case "round": return L("udl.videoMessage")
        case "video": return L("zvonok.video")
        case "sticker": return L("udl.sticker")
        case "music": return L("udl.music")
        case "file": return L("udl.file")
        case "location": return L("udl.location")
        case "contact": return L("udl.contact")
        case "poll": return L("udl.poll")
        default: return L("udl.message")
        }
    }

    private static func author(_ e: UdlEntry) -> String {
        if e.authorId != 0, let name = localName(e.authorId), !name.isEmpty {
            return name
        }
        return e.author.isEmpty ? L("udl.someone") : e.author
    }

    private static func title(_ e: UdlEntry, count: Int, same: Bool) -> String {
        if let chat = e.chatTitle, !chat.isEmpty {
            if e.chatIsBroadcast == true {
                return L(count == 1 ? "udl.messageDeletedChannel" : "udl.messagesDeletedChannel") + chat
            }
            if !same {
                return L("udl.messagesDeletedGroup") + chat
            }
            return author(e) + L(count == 1 ? "udl.deletedMessageGroup" : "udl.deletedMessagesGroup") + chat
        }
        return author(e) + L(count == 1 ? "udl.deletedMessage" : "udl.deletedMessages")
    }

    private static func body(_ e: UdlEntry) -> String {
        if e.text.isEmpty {
            return media(e.mediaKind)
        }
        return e.text.count > 300 ? String(e.text.prefix(300)) + "..." : e.text
    }

    private static func send(_ e: UdlEntry, title: String, body: String, user: Int64) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.threadIdentifier = "snowgram.deleted.\(e.peerId)"
        content.categoryIdentifier = "snowgram.deleted"
        content.userInfo = [
            "snowgramDeleted": true,
            "peerId": e.peerId,
            "userId": Int(user),
            "messageId.namespace": Int32(0),
            "messageId.id": e.messageId
        ]
        let request = UNNotificationRequest(identifier: "snowgram.deleted.\(e.accountId).\(e.peerId).\(e.messageId)", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1.0, repeats: false))
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    public static func post(_ entries: [UdlEntry], user: (Int64) -> Int64) {
        let s = SnowSettings.shared
        let muted = entries.reduce(into: [Int64: Bool]()) { $0[$1.accountId] = accMuted($1.accountId) }
        var groups: [[UdlEntry]] = []
        for e in entries {
            if muted[e.accountId] == true || peerHidden(e.accountId, e.peerId) {
                continue
            }
            if let broadcast = e.chatIsBroadcast, e.chatTitle != nil, broadcast ? s.uvedUdlNoKanal : s.uvedUdlNoGrup {
                continue
            }
            if let i = groups.firstIndex(where: { $0[0].accountId == e.accountId && $0[0].peerId == e.peerId }) {
                groups[i].append(e)
            } else {
                groups.append([e])
            }
        }
        for group in groups.prefix(5) {
            let first = group.min(by: { $0.messageId < $1.messageId })!
            if s.uvedSkrText || peerLocked(first.peerId) {
                let body = group.count == 1 ? L("udl.messageDeleted") : L("udl.messagesDeleted") + "\(group.count)"
                send(first, title: "Snowgram", body: body, user: user(first.accountId))
            } else if group.count <= 3 {
                for e in group {
                    send(e, title: title(e, count: 1, same: true), body: body(e), user: user(e.accountId))
                }
            } else {
                let same = !group.contains(where: { $0.authorId != first.authorId })
                send(first, title: title(first, count: group.count, same: same), body: L("udl.messagesDeleted") + "\(group.count)", user: user(first.accountId))
            }
        }
    }
}
