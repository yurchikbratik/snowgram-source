import Foundation
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import SnowProf
import SnowSettings

public func profGroupContext(_ peerId: EnginePeer.Id) -> EnginePeer.Id? {
    if peerId.namespace == Namespaces.Peer.CloudGroup || peerId.namespace == Namespaces.Peer.CloudChannel {
        return peerId
    }
    return nil
}

private func lastMessage(context: AccountContext, group: EnginePeer.Id, user: EnginePeer.Id) -> Signal<(id: EngineMessage.Id, thread: Int64?)?, NoError> {
    if user.namespace != Namespaces.Peer.CloudUser || profGroupContext(group) == nil {
        return .single(nil)
    }
    return context.engine.messages.searchMessages(location: .peer(peerId: group, fromId: user, tags: nil, reactions: nil, threadId: nil, minDate: nil, maxDate: nil), query: "", state: nil, limit: 5)
    |> take(1)
    |> map { value -> (id: EngineMessage.Id, thread: Int64?)? in
        for m in value.0.messages where m.author?.id == user {
            return (m.id, m.threadId)
        }
        return nil
    }
}

public struct ProfJoin {
    public let date: Int32
    public let broadcast: Bool
}

public enum ProfJoins {
    private static let lock = NSLock()
    private static var dates: [String: ProfJoin] = [:]
    private static var asked = Set<String>()

    private static func key(_ context: AccountContext, _ chat: EnginePeer.Id, _ user: EnginePeer.Id) -> String {
        "\(context.account.peerId.toInt64()):\(chat.toInt64()):\(user.toInt64())"
    }

    public static func cached(context: AccountContext, chat: EnginePeer.Id, user: EnginePeer.Id) -> ProfJoin? {
        lock.lock()
        defer { lock.unlock() }
        return dates[key(context, chat, user)]
    }

    private static func forget(_ k: String) {
        lock.lock()
        asked.remove(k)
        lock.unlock()
    }

    private static func store(_ k: String, date: Int32, broadcast: Bool) {
        if date <= 0 { return }
        lock.lock()
        dates[k] = ProfJoin(date: date, broadcast: broadcast)
        lock.unlock()
        ProfEpoch.bump()
    }

    public static func load(context: AccountContext, chat: EnginePeer.Id, user: EnginePeer.Id) {
        if user.namespace != Namespaces.Peer.CloudUser { return }
        let k = key(context, chat, user)
        lock.lock()
        let inserted = asked.insert(k).inserted
        lock.unlock()
        if !inserted { return }
        if chat.namespace == Namespaces.Peer.CloudGroup {
            let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.LegacyGroupParticipants(id: chat))
            |> deliverOnMainQueue).startStandalone(next: { participants in
                guard case let .known(list) = participants else {
                    ProfJoins.forget(k)
                    return
                }
                var date: Int32 = 0
                for p in list {
                    switch p {
                    case let .member(id, _, invitedAt, _), let .admin(id, _, invitedAt, _):
                        if id == user { date = invitedAt }
                    case .creator:
                        break
                    }
                }
                ProfJoins.store(k, date: date, broadcast: false)
            })
        } else if chat.namespace == Namespaces.Peer.CloudChannel {
            let _ = (combineLatest(context.engine.peers.fetchChannelParticipant(peerId: chat, participantId: user), context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: chat)))
            |> take(1)
            |> deliverOnMainQueue).startStandalone(next: { participant, peer in
                guard let participant else {
                    Queue.mainQueue().after(30.0) { ProfJoins.forget(k) }
                    return
                }
                var date: Int32 = 0
                if case let .member(_, invitedAt, _, _, _, _) = participant {
                    date = invitedAt
                }
                var broadcast = false
                if case let .channel(c) = peer, case .broadcast = c.info {
                    broadcast = true
                }
                ProfJoins.store(k, date: date, broadcast: broadcast)
            })
        }
    }
}

private var busy = false

private func openGroupMessage(context: AccountContext, nav: NavigationController, group: EnginePeer.Id, user: EnginePeer.Id, fallback: @escaping () -> Void) {
    if busy { return }
    busy = true
    let _ = (combineLatest(lastMessage(context: context, group: group, user: user), context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: group)))
    |> take(1)
    |> deliverOnMainQueue).startStandalone(next: { [weak nav] found, peer in
        busy = false
        guard let nav else { return }
        guard let found, let peer else {
            fallback()
            return
        }
        if case let .channel(channel) = peer, channel.flags.contains(.isForum), let thread = found.thread {
            let _ = context.sharedContext.navigateToForumThread(context: context, peerId: peer.id, threadId: thread, messageId: found.id, navigationController: nav, activateInput: nil, scrollToEndIfExists: false, keepStack: .always, animated: true).startStandalone()
            return
        }
        context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: nav, context: context, chatLocation: .peer(peer), subject: .message(id: .id(found.id), highlight: ChatControllerSubject.MessageHighlight(quote: nil), timecode: nil, setupReply: false), keepStack: .always, useExisting: true))
    })
}

public func profOpenLastMessage(context: AccountContext, nav: NavigationController, user: EnginePeer, group: EnginePeer.Id?) {
    let openPrivate: () -> Void = { [weak nav] in
        guard let nav else { return }
        context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: nav, context: context, chatLocation: .peer(user), keepStack: .always, scrollToEndIfExists: true))
    }
    guard let group else {
        openPrivate()
        return
    }
    openGroupMessage(context: context, nav: nav, group: group, user: user.id, fallback: openPrivate)
}

public func profOpenCommonGroup(context: AccountContext, nav: NavigationController?, group: EnginePeer, user: EnginePeer.Id, fallback: @escaping () -> Void) {
    guard SnowSettings.shared.profLastMsg, let nav, user.namespace == Namespaces.Peer.CloudUser, profGroupContext(group.id) != nil else {
        fallback()
        return
    }
    openGroupMessage(context: context, nav: nav, group: group.id, user: user, fallback: fallback)
}
