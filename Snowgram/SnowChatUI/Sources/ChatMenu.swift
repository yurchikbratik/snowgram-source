import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import SnowStrings

private let runDisposable = MetaDisposable()
private var runAlert: UIAlertController?

private func dismissLater(_ a: UIAlertController, attempt: Int) {
    if a.isBeingPresented || (a.presentingViewController == nil && attempt < 10) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { dismissLater(a, attempt: attempt + 1) }
        return
    }
    a.dismiss(animated: false)
}

public func chatRun(context: AccountContext, title: String, total: Int, doneTitle: String, toast: @escaping (String) -> Void, signal: Signal<Int, NoError>) {
    if let old = runAlert { dismissLater(old, attempt: 0) }
    var count = 0
    var finished = false
    let text: () -> String = { L("prof.done") + " \(count)" + (total > 0 ? " / \(total)" : "") }
    let a = UIAlertController(title: title, message: text(), preferredStyle: .alert)
    a.addAction(UIAlertAction(title: L("chat.stop"), style: .cancel) { _ in
        if finished { return }
        finished = true
        runDisposable.set(nil)
        runAlert = nil
        toast(L("chat.stopped") + " \(count)")
    })
    runAlert = a
    context.sharedContext.mainWindow?.presentNative(a)
    runDisposable.set((signal
    |> deliverOnMainQueue).start(next: { value in
        count = value
        a.message = text()
    }, completed: {
        if finished { return }
        finished = true
        dismissLater(a, attempt: 0)
        runAlert = nil
        toast(doneTitle + " \(count)")
    }))
}

private final class UdalitMoi {
    let engine: TelegramEngine
    let peerId: EnginePeer.Id
    let subscriber: Subscriber<Int, NoError>
    let disposable = MetaDisposable()
    var ids: [EngineMessage.Id] = []
    var deleted = 0

    init(engine: TelegramEngine, peerId: EnginePeer.Id, subscriber: Subscriber<Int, NoError>) {
        self.engine = engine
        self.peerId = peerId
        self.subscriber = subscriber
    }

    func search(_ state: SearchMessagesState?, pages: Int) {
        let location: SearchMessagesLocation = .peer(peerId: peerId, fromId: engine.account.peerId, tags: nil, reactions: nil, threadId: nil, minDate: nil, maxDate: nil)
        disposable.set((engine.messages.searchMessages(location: location, query: "", state: state, limit: 100)
        |> take(1)).start(next: { [weak self] result, next in
            guard let self else { return }
            for m in result.messages.map(EngineMessage.init) {
                if m.flags.contains(.Incoming) || m.id.namespace != Namespaces.Message.Cloud || m.id.peerId != self.peerId { continue }
                if !self.ids.contains(m.id) { self.ids.append(m.id) }
            }
            if result.completed || result.messages.isEmpty || pages >= 50 {
                self.batch()
            } else {
                self.search(next, pages: pages + 1)
            }
        }))
    }

    func batch() {
        if ids.isEmpty {
            subscriber.putNext(deleted)
            subscriber.putCompletion()
            return
        }
        let part = Array(ids.prefix(100))
        ids.removeFirst(part.count)
        disposable.set(engine.messages.deleteMessagesInteractively(messageIds: part, type: .forEveryone).start(completed: { [weak self] in
            guard let self else { return }
            self.deleted += part.count
            self.subscriber.putNext(self.deleted)
            self.batch()
        }))
    }
}

public func chatUdalitMoi(engine: TelegramEngine, peerId: EnginePeer.Id) -> Signal<Int, NoError> {
    return Signal { subscriber in
        let r = UdalitMoi(engine: engine, peerId: peerId, subscriber: subscriber)
        r.search(nil, pages: 0)
        return ActionDisposable { r.disposable.dispose() }
    }
}

public func chatUdalitMoiAsk(context: AccountContext, controller: ViewController?, peerId: EnginePeer.Id, toast: @escaping (String) -> Void) {
    ChatAct(context: context, controller: controller).confirm(L("chat.messagesDeletedEveryone"), title: L("settings.deleteAll"), ok: L("zvonok.delete")) {
        chatRun(context: context, title: L("chat.deletingMessages"), total: 0, doneTitle: L("chat.messagesDeleted"), toast: toast, signal: chatUdalitMoi(engine: context.engine, peerId: peerId))
    }
}

public func chatPovtor(engine: TelegramEngine, peerId: EnginePeer.Id, threadId: Int64?, content: EngineOutgoingMessageContent, count: Int, interval: Double) -> Signal<Int, NoError> {
    let total = max(0, min(count, 50))
    let gap = max(1.0, interval)
    var result: Signal<Int, NoError> = .single(0)
    for i in 0 ..< total {
        result = result |> mapToSignal { _ -> Signal<Int, NoError> in
            let send = engine.messages.enqueueOutgoingMessage(to: peerId, replyTo: nil, threadId: threadId, content: content) |> mapToSignal { _ -> Signal<Int, NoError> in .complete() }
            return send |> then(.single(i + 1) |> delay(i + 1 < total ? gap : 0.0, queue: Queue.concurrentDefaultQueue()))
        }
    }
    return result
}

public func chatPovtorAsk(context: AccountContext, controller: ViewController?, peerId: EnginePeer.Id, threadId: Int64?, text: String, entities: [MessageTextEntity], toast: @escaping (String) -> Void) {
    let act = ChatAct(context: context, controller: controller)
    act.choice(L("chat.howMany"), [2, 3, 5, 10, 20, 50].map { (title: "\($0)", value: $0) }, current: -1) { count in
        act.choice(L("chat.pauseBetween"), [1, 2, 5, 10, 30, 60].map { (title: "\($0) " + L("skr.s"), value: $0) }, current: -1) { interval in
            chatRun(context: context, title: L("chat.repeatSend"), total: count, doneTitle: L("zvonok.sent"), toast: toast, signal: chatPovtor(engine: context.engine, peerId: peerId, threadId: threadId, content: .text(text, entities), count: count, interval: Double(interval)))
        }
    }
}

public func chatKick(engine: TelegramEngine, chat: EnginePeer.Id, user: EnginePeer.Id) -> Signal<Void, NoError> {
    if chat.namespace == Namespaces.Peer.CloudChannel {
        let ban = engine.peers.updateChannelMemberBannedRights(peerId: chat, memberId: user, rights: TelegramChatBannedRights(flags: [.banReadMessages], untilDate: Int32.max)) |> mapToSignal { _ -> Signal<Void, NoError> in .complete() }
        let unban = engine.peers.updateChannelMemberBannedRights(peerId: chat, memberId: user, rights: nil) |> map { _ in () }
        return ban |> then(unban)
    }
    return engine.peers.removePeerMember(peerId: chat, memberId: user)
}

public func chatBan(engine: TelegramEngine, chat: EnginePeer.Id, user: EnginePeer.Id) -> Signal<Void, NoError> {
    if chat.namespace == Namespaces.Peer.CloudChannel {
        return engine.peers.updateChannelMemberBannedRights(peerId: chat, memberId: user, rights: TelegramChatBannedRights(flags: [.banReadMessages], untilDate: Int32.max)) |> map { _ in () }
    }
    return engine.peers.removePeerMember(peerId: chat, memberId: user)
}

public func chatAdminAsk(context: AccountContext, controller: ViewController?, ban: Bool, chat: EnginePeer.Id, user: EnginePeer.Id, toast: @escaping (String) -> Void) {
    ChatAct(context: context, controller: controller).confirm(ban ? L("chat.authorNot") : L("chat.authorAble"), title: ban ? L("chat.banAuthor") : L("chat.kickAuthor"), ok: ban ? L("chat.ban") : L("chat.kick")) {
        let signal = ban ? chatBan(engine: context.engine, chat: chat, user: user) : chatKick(engine: context.engine, chat: chat, user: user)
        let _ = (signal |> deliverOnMainQueue).startStandalone(completed: {
            toast(ban ? L("chat.banned") : L("chat.kicked"))
        })
    }
}

public func chatAdminRights(_ peer: EnginePeer?) -> (ban: Bool, delete: Bool) {
    switch peer {
    case let .channel(channel):
        guard case .group = channel.info else { return (false, false) }
        return (channel.hasPermission(.banMembers), channel.hasPermission(.deleteAllMessages))
    case let .legacyGroup(group):
        switch group.role {
        case .creator: return (true, true)
        case let .admin(rights, _): return (rights.rights.contains(.canBanUsers), rights.rights.contains(.canDeleteMessages))
        case .member: return (false, false)
        }
    default:
        return (false, false)
    }
}
