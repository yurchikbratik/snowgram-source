/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ItemListUI
import ItemListPeerItem
import PresentationDataUtils
import SnowChat
import SnowSettings
import SnowStrings

public func chatSlovaScreen(context: AccountContext, hide: Bool) -> ViewController {
    chatSpisok(
        context: context,
        title: hide ? L("settings.wordsHide") : L("settings.wordsMark"),
        addTitle: L("zvonok.addWord"),
        footer: L("zvonok.lineBetween"),
        prompt: L("zvonok.wordExpression"),
        placeholder: L("zvonok.word"),
        items: { ChatSlova.lines(hide: hide) },
        display: { ($0, "") },
        add: { line, done in
            if !ChatSlova.valid(line) {
                done(L("chat.entryCould"))
                return
            }
            ChatSlova.setLines(ChatSlova.lines(hide: hide) + [line], hide: hide)
            done(nil)
        },
        remove: { line in ChatSlova.setLines(ChatSlova.lines(hide: hide).filter { $0 != line }, hide: hide) },
        clear: { ChatSlova.setLines([], hide: hide) }
    )
}

public func chatSlovaValue(hide: Bool) -> String {
    let n = hide ? ChatSlova.hide.lines : ChatSlova.mark.lines
    return n == 0 ? "" : "\(n)"
}

private enum Vvod {
    case id(Int64)
    case name(String)

    static func parse(_ text: String) -> Vvod? {
        var v = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["https://t.me/", "http://t.me/", "t.me/", "tg://resolve?domain="] where v.lowercased().hasPrefix(prefix) {
            v = String(v.dropFirst(prefix.count))
            break
        }
        if v.lowercased().hasPrefix("id") {
            let rest = v.dropFirst(2).trimmingCharacters(in: CharacterSet(charactersIn: ": ").union(.whitespaces))
            if !rest.isEmpty && rest.allSatisfy({ $0.isASCII && $0.isNumber }) {
                v = rest
            }
        }
        if !v.isEmpty && v.allSatisfy({ $0.isASCII && $0.isNumber }) {
            if let n = Int64(v), n > 0 { return .id(n) }
            return nil
        }
        if v.hasPrefix("@") {
            v = String(v.dropFirst())
        }
        if let end = v.firstIndex(where: { $0 == "/" || $0 == "?" }) {
            v = String(v[..<end])
        }
        if v.count >= 4 && v.count <= 32, let first = v.first, first.isLetter, v.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }) {
            return .name(v)
        }
        return nil
    }
}

private func resolve(_ context: AccountContext, _ input: Vvod) -> Signal<EnginePeer?, NoError> {
    switch input {
    case let .id(value):
        return chatResolveUser(account: context.account, userId: value)
    case let .name(name):
        return context.engine.peers.resolvePeerByName(name: name, referrer: nil)
        |> mapToSignal { result -> Signal<EnginePeer?, NoError> in
            guard case let .result(peer) = result else { return .complete() }
            return .single(peer)
        }
        |> take(1)
    }
}

public func chatBanScreen(context: AccountContext) -> ViewController {
    var names: [Int64: String] = [:]
    var requested = Set<Int64>()
    var redraw: (() -> Void)?
    let pd = context.sharedContext.currentPresentationData.with { $0 }
    let title: (EnginePeer) -> String = { $0.displayTitle(strings: pd.strings, displayOrder: pd.nameDisplayOrder) }
    let loadNames: () -> Void = {
        for value in ChatBan.shared.all where requested.insert(value).inserted {
            let peerId = EnginePeer.Id(value)
            let signal: Signal<EnginePeer?, NoError> = peerId.namespace == Namespaces.Peer.CloudUser ? chatResolveUser(account: context.account, userId: peerId.id._internalGetInt64Value()) : context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
            let _ = (signal |> deliverOnMainQueue).startStandalone(next: { peer in
                if let peer {
                    names[value] = title(peer)
                    redraw?()
                }
            })
        }
    }
    return chatSpisok(
        context: context,
        title: L("zvonok.hiddenBlocked"),
        addTitle: L("zvonok.addId"),
        footer: L("zvonok.messagesThese"),
        prompt: L("zvonok.whoHide"),
        placeholder: L("prof.idUsername"),
        items: { ChatBan.shared.all.map { "\($0)" } },
        display: { stored in
            guard let value = Int64(stored) else { return (stored, "") }
            let id = EnginePeer.Id(value).id._internalGetInt64Value()
            if let name = names[value], !name.isEmpty {
                return (name, "ID \(id)")
            }
            return ("ID \(id)", "")
        },
        add: { text, done in
            guard let input = Vvod.parse(text) else {
                done(L("skr.typeId"))
                return
            }
            var answered = false
            let _ = (resolve(context, input) |> deliverOnMainQueue).startStandalone(next: { peer in
                answered = true
                if let peer {
                    if peer.id == context.account.peerId {
                        done(L("zvonok.youCannot"))
                        return
                    }
                    switch peer {
                    case .user, .channel:
                        names[peer.id.toInt64()] = title(peer)
                        requested.insert(peer.id.toInt64())
                        ChatBan.shared.add(peer.id.toInt64())
                        done(nil)
                    default:
                        done(L("zvonok.notPerson"))
                    }
                } else if case let .id(value) = input {
                    ChatBan.shared.add(EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(value)).toInt64())
                    done(nil)
                } else {
                    done(L("skr.nobodyFound"))
                }
            }, completed: {
                if !answered { done(L("skr.nobodyFound")) }
            })
        },
        remove: { stored in
            if let value = Int64(stored) { ChatBan.shared.remove(value) }
        },
        clear: { ChatBan.shared.clear() },
        observe: { bump in
            redraw = bump
            loadNames()
        }
    )
}

public func chatBanValue() -> String {
    let n = ChatBan.shared.all.count
    return n == 0 ? "" : "\(n)"
}

public func chatBanTitle(peer: EnginePeer) -> String? {
    let hidden = ChatBan.shared.has(peer.id.toInt64())
    switch peer {
    case let .user(user):
        if user.botInfo != nil {
            return hidden ? L("chat.showBot") : L("chat.hideBot")
        }
        return hidden ? L("chat.showUser") : L("settings.hideUser")
    case let .channel(channel):
        if case .broadcast = channel.info {
            return hidden ? L("chat.showChannel") : L("chat.hideChannel")
        }
        return nil
    default:
        return nil
    }
}

public func chatBanToggle(peerId: EnginePeer.Id) -> String {
    let v = peerId.toInt64()
    if ChatBan.shared.has(v) {
        ChatBan.shared.remove(v)
        return L("chat.visibleAgain")
    }
    ChatBan.shared.add(v)
    return L("stik.hidden")
}

private var confirmBypass = false

public func chatConfirmSend(context: AccountContext, gif: Bool, present: (ViewController) -> Void, proceed: @escaping () -> Void) -> Bool {
    if confirmBypass || !(gif ? SnowSettings.shared.stikGifConfirm : SnowSettings.shared.stikConfirm) {
        return false
    }
    let pd = context.sharedContext.currentPresentationData.with { $0 }
    present(textAlertController(context: context, title: nil, text: gif ? L("chat.sendGif") : L("chat.sendSticker"), actions: [
        TextAlertAction(type: .genericAction, title: pd.strings.Common_Cancel, action: {}),
        TextAlertAction(type: .defaultAction, title: L("zvonok.send"), action: {
            confirmBypass = true
            proceed()
            confirmBypass = false
        })
    ]))
    return true
}

public func avtoudlTitle(acc: Int64, peer: Int64) -> String {
    let current = Avtoudl.seconds(acc: acc, peer: peer) / 60
    return current > 0 ? L("settings.autoDeleteMy") + " " + Avtoudl.title(minutes: current) : L("settings.autoDeleteMy")
}

public func avtoudlChoose(context: AccountContext, controller: ViewController?, peerId: EnginePeer.Id) {
    let acc = context.account.peerId.toInt64()
    let peer = peerId.toInt64()
    ChatAct(context: context, controller: controller).choice(L("settings.autoDeleteMy"), Avtoudl.choices.map { (title: Avtoudl.title(minutes: $0), value: $0) }, current: Avtoudl.seconds(acc: acc, peer: peer) / 60) { value in
        Avtoudl.set(acc: acc, peer: peer, seconds: value * 60)
    }
}

private final class AvtoArgs {
    let context: AccountContext
    let change: (EnginePeer) -> Void
    let remove: (EnginePeer.Id) -> Void
    let reveal: (EnginePeer.Id?, EnginePeer.Id?) -> Void

    init(context: AccountContext, change: @escaping (EnginePeer) -> Void, remove: @escaping (EnginePeer.Id) -> Void, reveal: @escaping (EnginePeer.Id?, EnginePeer.Id?) -> Void) {
        self.context = context
        self.change = change
        self.remove = remove
        self.reveal = reveal
    }
}

private enum AvtoEntry: ItemListNodeEntry {
    case empty(String)
    case peer(Int32, EnginePeer, String, Bool)

    var section: ItemListSectionId { 0 }

    var stableId: Int64 {
        switch self {
        case .empty: return 0
        case let .peer(_, peer, _, _): return peer.id.toInt64()
        }
    }

    private var sortIndex: Int32 {
        switch self {
        case .empty: return 0
        case let .peer(i, _, _, _): return 1000 + i
        }
    }

    static func <(lhs: AvtoEntry, rhs: AvtoEntry) -> Bool {
        lhs.sortIndex < rhs.sortIndex
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let a = arguments as! AvtoArgs
        switch self {
        case let .empty(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: section)
        case let .peer(_, peer, delay, revealed):
            return ItemListPeerItem(presentationData: presentationData, systemStyle: .glass, dateTimeFormat: PresentationDateTimeFormat(), nameDisplayOrder: .firstLast, context: a.context, peer: peer, height: .peerList, aliasHandling: .threatSelfAsSaved, presence: nil, text: .text(delay, .secondary), label: .none, editing: ItemListPeerItemEditing(editable: true, editing: false, revealed: revealed), revealOptions: ItemListPeerItemRevealOptions(options: [ItemListPeerItemRevealOption(type: .destructive, title: L("chat.remove"), action: {
                a.remove(peer.id)
            })]), switchValue: nil, enabled: true, selectable: true, sectionId: section, action: {
                a.change(peer)
            }, setPeerIdWithRevealedOptions: { a.reveal($0, $1) }, removePeer: { a.remove($0) })
        }
    }
}

public func avtoudlScreen(context: AccountContext) -> ViewController {
    let acc = context.account.peerId.toInt64()
    let act = ChatAct(context: context, controller: nil)
    let revealed = ValuePromise<EnginePeer.Id?>(nil, ignoreRepeated: true)
    let revealedValue = Atomic<EnginePeer.Id?>(value: nil)
    let args = AvtoArgs(context: context, change: { peer in
        let v = peer.id.toInt64()
        act.choice(L("settings.autoDeleteMy"), Avtoudl.choices.map { (title: Avtoudl.title(minutes: $0), value: $0) }, current: Avtoudl.seconds(acc: acc, peer: v) / 60) { value in
            Avtoudl.set(acc: acc, peer: v, seconds: value * 60)
        }
    }, remove: { id in
        Avtoudl.set(acc: acc, peer: id.toInt64(), seconds: 0)
    }, reveal: { peerId, from in
        let current = revealedValue.with { $0 }
        if (peerId == nil && from == current) || (peerId != nil && from == nil) {
            let _ = revealedValue.swap(peerId)
            revealed.set(peerId)
        }
    })
    let rules = Signal<[Avtoudl.Rule], NoError> { subscriber in
        subscriber.putNext(Avtoudl.rules(acc: acc))
        let token = Avtoudl.observe {
            subscriber.putNext(Avtoudl.rules(acc: acc))
        }
        return ActionDisposable {
            Avtoudl.stopObserving(token)
        }
    }
    |> distinctUntilChanged
    let peers = rules
    |> mapToSignal { rules -> Signal<([Avtoudl.Rule], [EnginePeer.Id: EnginePeer?]), NoError> in
        if rules.isEmpty {
            return .single((rules, [:]))
        }
        return context.engine.data.subscribe(EngineDataMap(rules.map { TelegramEngine.EngineData.Item.Peer.Peer(id: EnginePeer.Id($0.peerId)) }))
        |> map { (rules, $0) }
    }
    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, peers, revealed.get())
    |> map { pd, value, revealedId -> (ItemListControllerState, (ItemListNodeState, Any)) in
        var entries: [AvtoEntry] = []
        var i: Int32 = 0
        for rule in value.0 {
            if let p = value.1[EnginePeer.Id(rule.peerId)], let peer = p {
                entries.append(.peer(i, peer, Avtoudl.title(minutes: rule.seconds / 60), revealedId == peer.id))
                i += 1
            }
        }
        if i == 0 {
            entries.append(.empty(L("obsh.noChats")))
        }
        let state = ItemListControllerState(presentationData: ItemListPresentationData(pd), title: .text(L("settings.chatsAuto")), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: pd.strings.Common_Back))
        let list = ItemListNodeState(presentationData: ItemListPresentationData(pd), entries: entries, style: .blocks, animateChanges: true)
        return (state, (list, args))
    }
    let controller = ItemListController(context: context, state: signal)
    act.controller = controller
    return controller
}
