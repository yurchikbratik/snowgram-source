import Foundation
import Postbox
import SwiftSignalKit
import SnowUdl
import SnowStrings

private let udlNamespace: Int32 = 1000

private func udlMessage(index: Int, peerId: PeerId, timestamp: Int32, incoming: Bool, author: Peer?, peers: SimpleDictionary<PeerId, Peer>, text: String, entities: [MessageTextEntity], media: [Media], extra: [MessageAttribute]) -> EngineMessage {
    var attributes: [MessageAttribute] = []
    if !entities.isEmpty {
        attributes.append(TextEntitiesMessageAttribute(entities: entities))
    }
    attributes.append(contentsOf: extra)
    let message = Message(
        stableId: UInt32.max - UInt32(index),
        stableVersion: 0,
        id: MessageId(peerId: peerId, namespace: udlNamespace, id: Int32.max - Int32(index)),
        globallyUniqueId: nil,
        groupingKey: nil,
        groupInfo: nil,
        threadId: nil,
        timestamp: timestamp,
        flags: incoming ? [.Incoming] : [],
        tags: [],
        globalTags: [],
        localTags: [],
        customTags: [],
        forwardInfo: nil,
        author: author,
        text: text,
        attributes: attributes,
        media: media,
        peers: peers,
        associatedMessages: SimpleDictionary(),
        associatedMessageIds: [],
        associatedMedia: [:],
        associatedThreadInfo: nil,
        associatedStories: [:]
    )
    return EngineMessage(message)
}

private func udlUser(_ id: PeerId, name: String) -> Peer {
    TelegramUser(id: id, accessHash: nil, firstName: name, lastName: nil, username: nil, phone: nil, photo: [], botInfo: nil, restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil)
}

private func udlNamed(_ name: String) -> Peer {
    var hash: Int64 = 0
    for scalar in name.unicodeScalars {
        hash = (hash &* 31 &+ Int64(scalar.value)) & 0xffffff
    }
    return udlUser(PeerId(namespace: Namespaces.Peer.Empty, id: PeerId.Id._internalFromInt64Value(hash)), name: name)
}

private func udlText(_ text: String, kind: String) -> String {
    let label: String
    switch kind {
    case "": label = ""
    case "photo": label = L("udl.photo")
    case "voice": label = L("udl.voiceMessage2")
    case "round": label = L("udl.videoMessage2")
    case "video": label = L("zvonok.video")
    case "sticker": label = L("udl.sticker")
    case "music": label = L("udl.music")
    case "file": label = L("udl.file")
    case "location": label = L("udl.location")
    case "contact": label = L("udl.contact")
    case "poll": label = L("udl.poll")
    default: label = kind
    }
    var body = text
    if !kind.isEmpty && body == "[" + kind + "]" {
        body = ""
    }
    if label.isEmpty {
        return body.isEmpty ? L("udl.noText") : body
    }
    return body.isEmpty ? "[" + label + "]" : "[" + label + "] " + body
}

public func udlLogMessages(engine: TelegramEngine, accountPeerId: PeerId, entries: [UdlEntry]) -> Signal<[EngineMessage], NoError> {
    var peerIds: [EnginePeer.Id] = [accountPeerId]
    var messageIds: [EngineMessage.Id] = []
    for entry in entries {
        let chatId = EnginePeer.Id(entry.peerId)
        if !peerIds.contains(chatId) {
            peerIds.append(chatId)
        }
        if entry.authorId != 0, !peerIds.contains(EnginePeer.Id(entry.authorId)) {
            peerIds.append(EnginePeer.Id(entry.authorId))
        }
        messageIds.append(EngineMessage.Id(peerId: chatId, namespace: Namespaces.Message.Cloud, id: entry.messageId))
    }
    let peersSignal = engine.data.get(EngineDataMap(peerIds.map { TelegramEngine.EngineData.Item.Peer.Peer(id: $0) }))
    let messagesSignal = engine.data.get(EngineDataMap(messageIds.map { TelegramEngine.EngineData.Item.Messages.Message(id: $0) }))
    return combineLatest(peersSignal, messagesSignal)
    |> map { peerMap, messageMap -> [EngineMessage] in
        var named: [String: Peer] = [:]
        var result: [EngineMessage] = []
        for i in 0 ..< entries.count {
            let entry = entries[i]
            if let stored = messageMap[messageIds[i]], let message = stored {
                var raw = message._asMessage()
                if raw.udlDeletedAt == nil {
                    raw = raw.withUpdatedAttributes(raw.attributes + [SnowgramDeletedMessageAttribute(deletedAt: entry.deletedAt)])
                }
                result.append(EngineMessage(raw))
                continue
            }
            let chatId = EnginePeer.Id(entry.peerId)
            var peers: [PeerId: Peer] = [:]
            if let value = peerMap[chatId], let chat = value {
                peers[chatId] = chat._asPeer()
            }
            var author: Peer?
            if entry.authorId != 0, let value = peerMap[EnginePeer.Id(entry.authorId)], let found = value {
                author = found._asPeer()
            } else if !entry.author.isEmpty {
                author = named[entry.author] ?? udlNamed(entry.author)
                named[entry.author] = author
            }
            if let author {
                peers[author.id] = author
            }
            result.append(udlMessage(index: i, peerId: chatId, timestamp: entry.date, incoming: entry.authorId != accountPeerId.toInt64(), author: author, peers: SimpleDictionary(peers), text: udlText(entry.text, kind: entry.mediaKind), entities: [], media: [], extra: [SnowgramDeletedMessageAttribute(deletedAt: entry.deletedAt)]))
        }
        return result
    }
}

public func udlArhivMessages(engine: TelegramEngine, accountPeerId: PeerId, chat: ArhivChat) -> Signal<[EngineMessage], NoError> {
    let chatId = EnginePeer.Id(chat.peerId)
    return combineLatest(
        engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: chatId)),
        engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: accountPeerId))
    )
    |> map { chatPeer, accountPeer -> [EngineMessage] in
        let isPrivate = chatId.namespace == Namespaces.Peer.CloudUser
        var chatRaw: Peer? = chatPeer?._asPeer()
        if chatRaw == nil && isPrivate && !chat.title.isEmpty {
            chatRaw = udlUser(chatId, name: chat.title)
        }
        var broadcast = false
        if let channel = chatRaw as? TelegramChannel, case .broadcast = channel.info {
            broadcast = true
        }
        let accountRaw: Peer? = accountPeer?._asPeer()
        var base: [PeerId: Peer] = [:]
        if let chatRaw {
            base[chatId] = chatRaw
        }
        if let accountRaw {
            base[accountPeerId] = accountRaw
        }
        var named: [String: Peer] = [:]
        var result: [EngineMessage] = []
        for i in 0 ..< chat.messages.count {
            let item = chat.messages[i]
            var author: Peer?
            if item.outgoing {
                author = accountRaw
            } else if isPrivate || broadcast || item.author.isEmpty {
                author = chatRaw
            } else {
                author = named[item.author] ?? udlNamed(item.author)
                named[item.author] = author
            }
            var peers = base
            if let author {
                peers[author.id] = author
            }
            result.append(udlMessage(index: i, peerId: chatId, timestamp: item.date, incoming: !item.outgoing, author: author, peers: SimpleDictionary(peers), text: udlText(item.text, kind: item.mediaKind), entities: [], media: [], extra: []))
        }
        return result
    }
}

public func udlVersionMessages(_ message: EngineMessage) -> [EngineMessage]? {
    let raw = message._asMessage()
    let versions = raw.udlVersions
    if versions.isEmpty {
        return nil
    }
    let entities = raw.udlVersionEntities
    let incoming = raw.flags.contains(.Incoming)
    let media = raw.media.filter { !($0 is TelegramMediaWebpage) }
    var result: [EngineMessage] = []
    for i in 0 ..< versions.count {
        let version = versions[i]
        var extra: [MessageAttribute] = []
        if version.date != raw.timestamp {
            extra.append(EditedMessageAttribute(date: version.date, isHidden: false))
        }
        result.append(udlMessage(index: i, peerId: raw.id.peerId, timestamp: version.date, incoming: incoming, author: raw.author, peers: raw.peers, text: version.text, entities: i < entities.count ? entities[i] : [], media: media, extra: extra))
    }
    let date = raw.editedTime ?? max(raw.timestamp, versions[versions.count - 1].date)
    result.append(udlMessage(index: versions.count, peerId: raw.id.peerId, timestamp: date, incoming: incoming, author: raw.author, peers: raw.peers, text: raw.text, entities: raw.textEntitiesAttribute?.entities ?? [], media: raw.media, extra: [EditedMessageAttribute(date: date, isHidden: false)]))
    return result
}
