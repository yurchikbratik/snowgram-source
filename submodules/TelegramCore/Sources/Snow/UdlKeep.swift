import Foundation
import Postbox
import SwiftSignalKit
import SnowUdl
import SnowSettings
import SnowStorage

func udlMediaKind(_ message: Message) -> String {
    for media in message.media {
        if media is TelegramMediaImage {
            return "photo"
        } else if let file = media as? TelegramMediaFile {
            if file.isVoice { return "voice" }
            if file.isInstantVideo { return "round" }
            if file.isVideo { return "video" }
            if file.isSticker { return "sticker" }
            if file.isMusic { return "music" }
            return "file"
        } else if media is TelegramMediaMap {
            return "location"
        } else if media is TelegramMediaContact {
            return "contact"
        } else if media is TelegramMediaPoll {
            return "poll"
        }
    }
    return ""
}

func udlHasMedia(_ message: Message) -> Bool {
    message.media.contains(where: { $0 is TelegramMediaImage || $0 is TelegramMediaFile || $0 is TelegramMediaWebpage })
}

func udlHandlesDeletions() -> Bool {
    let s = SnowSettings.shared
    return s.udlShow || s.udlLog || s.uvedUdl
}

private func udlAnnounces(transaction: Transaction, message: Message, now: Int32) -> Bool {
    if let author = message.author as? TelegramUser, author.botInfo != nil {
        return false
    }
    if let user = transaction.getPeer(message.id.peerId) as? TelegramUser, user.botInfo != nil {
        return false
    }
    if message.id.peerId.namespace == Namespaces.Peer.CloudUser && message.id.peerId.id._internalGetInt64Value() == 777000 {
        return false
    }
    if message.attributes.contains(where: { $0 is AutoremoveTimeoutMessageAttribute || $0 is AutoclearTimeoutMessageAttribute }) {
        return false
    }
    if let settings = transaction.getPeerNotificationSettings(id: message.id.peerId) as? TelegramPeerNotificationSettings, case let .muted(until) = settings.muteState, until > now {
        return false
    }
    return true
}

private func udlMark(transaction: Transaction, id: MessageId, now: Int32) {
    transaction.updateMessage(id, update: { current in
        var forward: StoreMessageForwardInfo?
        if let info = current.forwardInfo {
            forward = StoreMessageForwardInfo(authorId: info.author?.id, sourceId: info.source?.id, sourceMessageId: info.sourceMessageId, date: info.date, authorSignature: info.authorSignature, psaType: info.psaType, flags: info.flags)
        }
        var attributes = current.attributes
        attributes.removeAll(where: { $0 is SnowgramDeletedMessageAttribute })
        attributes.append(SnowgramDeletedMessageAttribute(deletedAt: now))
        return .update(StoreMessage(id: current.id, customStableId: nil, globallyUniqueId: current.globallyUniqueId, groupingKey: current.groupingKey, threadId: current.threadId, timestamp: current.timestamp, flags: StoreMessageFlags(current.flags), tags: current.tags, globalTags: current.globalTags, localTags: current.localTags, forwardInfo: forward, authorId: current.author?.id, text: current.text, attributes: attributes, media: current.media))
    })
}

public func udlHandleServerDeletion(transaction: Transaction, accountPeerId: PeerId, ids: [MessageId], announce: Bool = true) -> [MessageId] {
    let s = SnowSettings.shared
    if !s.udlShow && !s.udlLog && !s.uvedUdl {
        return ids
    }
    let now = Int32(clamping: Int(Date().timeIntervalSince1970))
    var remaining: [MessageId] = []
    var entries: [UdlEntry] = []
    var notices: [UdlEntry] = []
    var withMedia: [MessageId] = []
    for id in ids {
        guard id.namespace == Namespaces.Message.Cloud, id.peerId.namespace != Namespaces.Peer.SecretChat, let message = transaction.getMessage(id) else {
            remaining.append(id)
            continue
        }
        if message.udlDeletedAt != nil {
            continue
        }
        if message.media.contains(where: { $0 is TelegramMediaAction }) || message.containsSecretMedia {
            remaining.append(id)
            continue
        }
        let incoming = message.flags.contains(.Incoming)
        let kind = udlMediaKind(message)
        if s.udlLog || s.uvedUdl {
            var title: String?
            var broadcast: Bool?
            if let chat = transaction.getPeer(id.peerId), !(chat is TelegramUser) {
                title = chat.debugDisplayTitle
                if let channel = chat as? TelegramChannel, case .broadcast = channel.info {
                    broadcast = true
                } else {
                    broadcast = false
                }
            }
            var text = ""
            if !kind.isEmpty && message.text.isEmpty {
                text = "[" + kind + "]"
            } else if s.udlText {
                text = message.text
            }
            let entry = UdlEntry(accountId: accountPeerId.toInt64(), peerId: id.peerId.toInt64(), messageId: id.id, authorId: message.author?.id.toInt64() ?? 0, author: message.author?.debugDisplayTitle ?? "", text: text, mediaKind: kind, date: message.timestamp, deletedAt: now, chatTitle: title, chatIsBroadcast: broadcast)
            if s.udlLog {
                entries.append(entry)
            }
            if s.uvedUdl && incoming && announce && udlAnnounces(transaction: transaction, message: message, now: now) {
                var notice = entry
                notice.text = message.text
                notices.append(notice)
            }
        }
        if s.udlShow && (incoming || s.udlSvoi) {
            if s.udlMedia && udlHasMedia(message) {
                withMedia.append(id)
            }
            udlMark(transaction: transaction, id: id, now: now)
        } else {
            remaining.append(id)
        }
    }
    UdlKept.add(acc: accountPeerId.toInt64(), ids: withMedia)
    UdlLog.append(entries)
    var perPeer: [Int64: Int] = [:]
    for notice in notices {
        perPeer[notice.peerId, default: 0] += 1
    }
    let announced = notices.filter { perPeer[$0.peerId, default: 0] <= 10 }
    if !announced.isEmpty, let handler = UdlLog.onDeleted {
        handler(announced)
    }
    return remaining
}

func udlOwnDeleted(transaction: Transaction, accountPeerId: PeerId, ids: [MessageId], type: InteractiveMessagesDeletionType) -> Set<MessageId> {
    var kept = Set<MessageId>()
    let s = SnowSettings.shared
    if type == .forLocalPeer || !s.udlShow || !s.udlSvoi {
        return kept
    }
    var withMedia: [MessageId] = []
    let now = Int32(clamping: Int(Date().timeIntervalSince1970))
    for id in ids {
        guard id.namespace == Namespaces.Message.Cloud, id.peerId.namespace != Namespaces.Peer.SecretChat, let message = transaction.getMessage(id) else {
            continue
        }
        if message.flags.contains(.Incoming) || message.udlDeletedAt != nil || message.media.contains(where: { $0 is TelegramMediaAction }) {
            continue
        }
        kept.insert(id)
        if s.udlMedia && udlHasMedia(message) {
            withMedia.append(id)
        }
        udlMark(transaction: transaction, id: id, now: now)
    }
    UdlKept.add(acc: accountPeerId.toInt64(), ids: withMedia)
    return kept
}

func udlIsKept(transaction: Transaction, id: MessageId) -> Bool {
    transaction.getMessage(id)?.udlDeletedAt != nil
}

enum UdlKept {
    private static let maxPerAccount = 20000
    private static let file = JSONFile<[String: [String]]>(name: "deleted_media_ids.json", fallback: [:])
    private static let seeded = "seeded"

    private static func key(_ id: MessageId) -> String {
        "\(id.peerId.toInt64()):\(id.namespace):\(id.id)"
    }

    private static func parse(_ text: String) -> MessageId? {
        let parts = text.split(separator: ":")
        guard parts.count == 3, let peer = Int64(parts[0]), let namespace = Int32(parts[1]), let id = Int32(parts[2]) else {
            return nil
        }
        return MessageId(peerId: PeerId(peer), namespace: namespace, id: id)
    }

    static func add(acc: Int64, ids: [MessageId]) {
        if ids.isEmpty { return }
        file.update { all in
            var list = all[String(acc)] ?? []
            var known = Set(list)
            for id in ids where known.insert(key(id)).inserted {
                list.append(key(id))
            }
            if list.count > maxPerAccount {
                list.removeFirst(list.count - maxPerAccount)
            }
            all[String(acc)] = list
        }
    }

    static func ids(acc: Int64) -> [MessageId] {
        (file.value[String(acc)] ?? []).compactMap { parse($0) }
    }

    static func remove(acc: Int64, ids: [MessageId]) {
        if ids.isEmpty { return }
        let gone = Set(ids.map { key($0) })
        file.update { $0[String(acc)]?.removeAll(where: { gone.contains($0) }) }
    }

    static func seed(acc: Int64, transaction: Transaction) {
        let marker = String(acc)
        if (file.value[seeded] ?? []).contains(marker) {
            return
        }
        var found: [MessageId] = []
        for entry in UdlLog.entries(acc: acc, peer: nil) {
            let id = MessageId(peerId: PeerId(entry.peerId), namespace: Namespaces.Message.Cloud, id: entry.messageId)
            if let message = transaction.getMessage(id), message.udlDeletedAt != nil, udlHasMedia(message) {
                found.append(id)
            }
        }
        add(acc: acc, ids: found)
        file.update { $0[seeded, default: []].append(marker) }
    }
}

func udlKeptMessages(account: Account) -> Signal<[Message], NoError> {
    let acc = account.peerId.toInt64()
    return account.postbox.transaction { transaction -> [Message] in
        UdlKept.seed(acc: acc, transaction: transaction)
        var result: [Message] = []
        var gone: [MessageId] = []
        for id in UdlKept.ids(acc: acc) {
            if let message = transaction.getMessage(id), message.udlDeletedAt != nil {
                result.append(message)
            } else {
                gone.append(id)
            }
        }
        UdlKept.remove(acc: acc, ids: gone)
        return result
    }
}

func udlArhivHistory(transaction: Transaction, accountPeerId: PeerId?, peerId: PeerId) {
    if !SnowSettings.shared.udlArhiv || peerId.namespace == Namespaces.Peer.SecretChat {
        return
    }
    var messages: [ArhivMsg] = []
    transaction.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: UdlArhiv.maxMessages, { message in
        if message.media.contains(where: { $0 is TelegramMediaAction }) {
            return true
        }
        messages.append(ArhivMsg(id: message.id.id, date: message.timestamp, outgoing: !message.flags.contains(.Incoming), author: message.author?.debugDisplayTitle ?? "", text: message.text, mediaKind: udlMediaKind(message)))
        return true
    })
    if messages.isEmpty { return }
    UdlArhiv.add(ArhivChat(accountId: accountPeerId?.toInt64() ?? 0, peerId: peerId.toInt64(), title: transaction.getPeer(peerId)?.debugDisplayTitle ?? "", archivedAt: Int32(clamping: Int(Date().timeIntervalSince1970)), messages: messages))
}
