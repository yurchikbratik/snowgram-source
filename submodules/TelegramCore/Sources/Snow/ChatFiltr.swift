import Foundation
import Postbox
import SwiftSignalKit
import SnowSettings
import SnowChat

private final class ChatBlocked {
    static let shared = ChatBlocked()

    private final class Entry {
        var ids = Set<Int64>()
        var lastStart: Double = 0
        var context: BlockedPeersContext?
        let disposable = MetaDisposable()
    }

    private let lock = NSLock()
    private var entries: [Int64: Entry] = [:]
    private(set) var revision = 0

    func has(_ id: Int64, acc: Int64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return entries[acc]?.ids.contains(id) ?? false
    }

    func changed(acc: Int64, peer: Int64, blocked: Bool) {
        lock.lock()
        guard let e = entries[acc] else {
            lock.unlock()
            return
        }
        let changed = blocked ? e.ids.insert(peer).inserted : e.ids.remove(peer) != nil
        e.lastStart = 0
        if changed { revision += 1 }
        lock.unlock()
        if changed { ChatFiltr.changed() }
    }

    func prepare(account: Account) {
        let acc = account.peerId.toInt64()
        let now = CFAbsoluteTimeGetCurrent()
        lock.lock()
        let e = entries[acc] ?? Entry()
        entries[acc] = e
        if now - e.lastStart < 300.0 {
            lock.unlock()
            return
        }
        e.lastStart = now
        lock.unlock()
        Queue.mainQueue().async {
            let context = BlockedPeersContext(account: account, subject: .blocked)
            e.context = context
            e.disposable.set((context.state
            |> deliverOnMainQueue).start(next: { [weak self, weak e, weak context] state in
                guard let self, let e else { return }
                let next = Set(state.peers.map { $0.peerId.toInt64() })
                self.lock.lock()
                let changed = e.ids != next
                e.ids = next
                if changed { self.revision += 1 }
                self.lock.unlock()
                if changed { ChatFiltr.changed() }
                if state.canLoadMore && !state.isLoadingMore {
                    context?.loadMore()
                }
            }))
        }
    }
}

func chatBlockedChanged(accountPeerId: PeerId, peerId: PeerId, isBlocked: Bool) {
    Queue.mainQueue().async {
        ChatBlocked.shared.changed(acc: accountPeerId.toInt64(), peer: peerId.toInt64(), blocked: isBlocked)
    }
}

private struct Flags {
    var blocked = false
    var join = false
    var pin = false
    var photo = false
    var words = false
    var links = false
    var gifts = false
    var ban = false

    var any: Bool { blocked || join || pin || photo || words || links || gifts || ban }
}

public enum ChatFiltr {
    private static let lock = NSLock()
    private static var epoch = 0
    private static var flagsEpoch = -1
    private static var flags = Flags()
    private static var decisions: [Int64: [MessageId: (sig: Int, hidden: Bool)]] = [:]
    private static var count = 0
    private static var observers: [Int: () -> Void] = [:]
    private static var lastId = 0

    private static let setup: Void = {
        _ = SnowSettings.shared.observe { k in
            if k.isEmpty || k.hasPrefix("hide") || k.hasPrefix("fltr") || k == "skrBlok" {
                ChatFiltr.changed()
            }
        }
        _ = ChatBan.shared.observe { ChatFiltr.changed() }
    }()

    public static var revision: Int {
        lock.lock()
        defer { lock.unlock() }
        return epoch
    }

    static func changed() {
        lock.lock()
        epoch += 1
        let all = Array(observers.values)
        lock.unlock()
        DispatchQueue.main.async {
            all.forEach { $0() }
        }
    }

    public static func observe(_ f: @escaping () -> Void) -> Int {
        _ = setup
        lock.lock()
        defer { lock.unlock() }
        lastId += 1
        observers[lastId] = f
        return lastId
    }

    public static func stopObserving(_ id: Int) {
        lock.lock()
        observers[id] = nil
        lock.unlock()
    }

    fileprivate static func current() -> Flags {
        _ = setup
        lock.lock()
        defer { lock.unlock() }
        if flagsEpoch != epoch {
            flagsEpoch = epoch
            decisions.removeAll()
            count = 0
            flags = build()
        }
        return flags
    }

    fileprivate static func build() -> Flags {
        let s = SnowSettings.shared
        var f = Flags()
        f.blocked = s.skrBlok
        f.join = s.hideServiceJoin
        f.pin = s.hideServicePin
        f.photo = s.hideServicePhoto
        f.words = ChatSlova.hide.regex != nil
        f.links = s.fltrLinks
        f.gifts = s.hideGifts
        f.ban = !ChatBan.shared.isEmpty
        return f
    }

    fileprivate static func cached(_ id: MessageId, acc: Int64, sig: Int) -> Bool? {
        lock.lock()
        defer { lock.unlock() }
        if let v = decisions[acc]?[id], v.sig == sig { return v.hidden }
        return nil
    }

    fileprivate static func store(_ id: MessageId, acc: Int64, sig: Int, hidden: Bool) {
        lock.lock()
        if count > 6000 {
            decisions.removeAll()
            count = 0
        }
        if decisions[acc, default: [:]].updateValue((sig, hidden), forKey: id) == nil {
            count += 1
        }
        lock.unlock()
    }
}

private func isGift(_ action: TelegramMediaActionType) -> Bool {
    switch action {
    case .giftPremium, .giftCode, .giftStars, .prizeStars, .starGift, .starGiftUnique, .giftTon, .starGiftPurchaseOffer, .starGiftPurchaseOfferDeclined:
        return true
    default:
        return false
    }
}

private func serviceKind(_ action: TelegramMediaActionType) -> Int {
    switch action {
    case .addedMembers, .removedMembers, .joinedByLink, .joinedByRequest:
        return 1
    case .pinnedMessageUpdated:
        return 2
    case .photoUpdated, .titleUpdated:
        return 3
    default:
        return 0
    }
}

private func hasLink(_ message: Message) -> Bool {
    guard let attribute = message.textEntitiesAttribute else { return false }
    return attribute.entities.contains { entity in
        switch entity.type {
        case .Url, .TextUrl: return true
        default: return false
        }
    }
}

private func isGroup(_ message: Message) -> Bool {
    let peerId = message.id.peerId
    if peerId.namespace == Namespaces.Peer.CloudGroup {
        return true
    }
    if peerId.namespace == Namespaces.Peer.CloudChannel, let channel = message.peers[peerId] as? TelegramChannel, case .group = channel.info {
        return true
    }
    return false
}

private func hides(_ message: Message, _ f: Flags, blocked: (Int64) -> Bool) -> Bool {
    for media in message.media {
        guard let action = media as? TelegramMediaAction else { continue }
        if f.gifts && isGift(action.action) {
            return true
        }
        let kind = serviceKind(action.action)
        if kind != 0 && isGroup(message) && ((kind == 1 && f.join) || (kind == 2 && f.pin) || (kind == 3 && f.photo)) {
            return true
        }
        return false
    }
    if !message.flags.contains(.Incoming) {
        return false
    }
    if let author = message.author {
        let sender = author.id.toInt64()
        if f.ban && ChatBan.shared.has(sender) && (author is TelegramUser || author.id != message.id.peerId) {
            return true
        }
        if blocked(sender) {
            return true
        }
    }
    if !message.text.isEmpty {
        if f.words && ChatSlova.hide.matches(message.text) {
            return true
        }
        if f.links && isGroup(message) && hasLink(message) {
            return true
        }
    }
    return false
}

public func snowPrepareHiding(account: Account) {
    if SnowSettings.shared.skrBlok {
        ChatBlocked.shared.prepare(account: account)
    }
}

public func snowHidesMessage(_ message: Message, accountPeerId: PeerId) -> Bool {
    let acc = accountPeerId.toInt64()
    let f = ChatFiltr.current()
    if !f.any {
        return false
    }
    var h = Hasher()
    h.combine(message.text)
    h.combine(message.attributes.count)
    h.combine(message.media.count)
    h.combine(ChatBlocked.shared.revision)
    let sig = h.finalize()
    if let v = ChatFiltr.cached(message.id, acc: acc, sig: sig) {
        return v
    }
    let hidden = hides(message, f, blocked: { f.blocked && ChatBlocked.shared.has($0, acc: acc) })
    ChatFiltr.store(message.id, acc: acc, sig: sig, hidden: hidden)
    return hidden
}

public func snowVisibleChatListMessages(_ messages: [EngineMessage], accountPeerId: PeerId) -> [EngineMessage] {
    if messages.isEmpty {
        return messages
    }
    var out: [EngineMessage] = []
    var changed = false
    for message in messages {
        let raw = message._asMessage()
        if snowHidesMessage(raw, accountPeerId: accountPeerId) {
            changed = true
            continue
        }
        let masked = snowWithoutHiddenReply(scamMasked(raw, accountPeerId: accountPeerId), accountPeerId: accountPeerId)
        if masked !== raw {
            changed = true
            out.append(EngineMessage(masked))
        } else {
            out.append(message)
        }
    }
    return changed ? out : messages
}

public func snowVisibleGroup(_ item: EngineChatList.GroupItem, accountPeerId: PeerId) -> EngineChatList.GroupItem {
    guard let top = item.topMessage else { return item }
    let visible = snowVisibleChatListMessages([top], accountPeerId: accountPeerId).first
    if visible === top {
        return item
    }
    return EngineChatList.GroupItem(id: item.id, topMessage: visible, items: item.items, unreadCount: item.unreadCount)
}

public func snowWithoutHiddenReply(_ message: Message, accountPeerId: PeerId) -> Message {
    let f = ChatFiltr.current()
    if !f.any {
        return message
    }
    let acc = accountPeerId.toInt64()
    var drop = false
    for attribute in message.attributes {
        if let attribute = attribute as? ReplyMessageAttribute {
            if let threadId = message.threadId, Int32(clamping: threadId) == attribute.messageId.id { continue }
            if let replied = message.associatedMessages[attribute.messageId], snowHidesMessage(replied, accountPeerId: accountPeerId) {
                drop = true
            }
        } else if let attribute = attribute as? QuotedReplyMessageAttribute, let author = attribute.peerId, author != accountPeerId {
            let id = author.toInt64()
            if (f.ban && ChatBan.shared.has(id)) || (f.blocked && ChatBlocked.shared.has(id, acc: acc)) {
                drop = true
            }
        }
    }
    if !drop { return message }
    let attributes = message.attributes.filter { attribute in
        if let attribute = attribute as? ReplyMessageAttribute {
            if let threadId = message.threadId, Int32(clamping: threadId) == attribute.messageId.id { return true }
            return false
        }
        return !(attribute is QuotedReplyMessageAttribute)
    }
    return message.withUpdatedAttributes(attributes).withUpdatedStableVersion(stableVersion: message.stableVersion &+ 0x2000_0000)
}

private final class HiddenUnread {
    static let shared = HiddenUnread()

    private let lock = NSLock()
    private var checked: [Int64: [PeerId: MessageId]] = [:]

    func begin(acc: Int64, id: MessageId) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if checked[acc]?[id.peerId] == id { return false }
        checked[acc, default: [:]][id.peerId] = id
        return true
    }
}

public func snowReadHiddenUnread(account: Account, topMessage: Message, unreadCount: Int32) {
    guard unreadCount > 0, unreadCount <= 50, topMessage.flags.contains(.Incoming), topMessage.id.namespace == Namespaces.Message.Cloud else { return }
    let acc = account.peerId
    if !snowHidesMessage(topMessage, accountPeerId: acc) { return }
    if !HiddenUnread.shared.begin(acc: acc.toInt64(), id: topMessage.id) { return }
    let top = topMessage.index
    Queue.mainQueue().async {
        let messages = TelegramEngine(account: account).messages
        if unreadCount == 1 {
            let _ = messages.applyMaxReadIndexInteractively(index: top).start()
            return
        }
        let signal = account.viewTracker.aroundMessageHistoryViewForLocation(.peer(peerId: top.id.peerId, threadId: nil), index: .upperBound, anchorIndex: .upperBound, count: Int(unreadCount) + 10, fixedCombinedReadStates: nil)
        |> filter { view, _, _ in !view.isLoading }
        |> take(1)
        |> timeout(15.0, queue: Queue.concurrentDefaultQueue(), alternate: .complete())
        let _ = (signal
        |> deliverOnMainQueue).start(next: { view, _, _ in
            guard let last = view.entries.last, last.message.index >= top else { return }
            var unread = 0
            for entry in view.entries where entry.message.flags.contains(.Incoming) && !entry.isRead {
                if !snowHidesMessage(entry.message, accountPeerId: acc) { return }
                unread += 1
            }
            if unread < Int(unreadCount) { return }
            let _ = messages.applyMaxReadIndexInteractively(index: last.message.index).start()
        })
    }
}

public func snowHiddenTailReadIndex(view: MessageHistoryView, accountPeerId: PeerId, visibleMax: MessageIndex?, isThread: Bool) -> MessageIndex? {
    guard view.laterId == nil, !view.holeLater, let last = view.entries.last else { return nil }
    if isThread && last.message.id.namespace != Namespaces.Message.Cloud { return nil }
    if !snowHidesMessage(last.message, accountPeerId: accountPeerId) { return nil }
    for entry in view.entries.reversed() {
        if !snowHidesMessage(entry.message, accountPeerId: accountPeerId) {
            guard let visibleMax, visibleMax >= entry.message.index else { return nil }
            break
        }
    }
    if let visibleMax, visibleMax >= last.message.index { return nil }
    return last.message.index
}
