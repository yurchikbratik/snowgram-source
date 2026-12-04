import Foundation
import UIKit
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramPresentationData
import AccountContext
import ItemListUI
import ItemListPeerItem
import PresentationDataUtils
import UndoUI
import SnowSkr
import SnowZamok
import SnowStrings

private final class Weak {
    weak var value: ViewController?
}

private func openChat(_ context: AccountContext, _ controller: ViewController?, _ peer: EnginePeer) {
    guard let nav = controller?.navigationController as? NavigationController else { return }
    context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: nav, context: context, chatLocation: .peer(peer)))
}

private func changes<T>(_ read: @escaping () -> T) -> Signal<T, NoError> {
    return Signal { subscriber in
        subscriber.putNext(read())
        let token = SkrChats.shared.observe { subscriber.putNext(read()) }
        return ActionDisposable { SkrChats.shared.stopObserving(token) }
    }
}

struct PeerAction {
    let title: String
    let destructive: Bool
    let needsPeers: Bool
    let run: ([Int64], ViewController?) -> Void
}

private final class PeerArgs {
    let context: AccountContext
    let open: (EnginePeer) -> Void
    let remove: (EnginePeer.Id) -> Void
    let reveal: (EnginePeer.Id?, EnginePeer.Id?) -> Void
    let tap: (Int) -> Void

    init(context: AccountContext, open: @escaping (EnginePeer) -> Void, remove: @escaping (EnginePeer.Id) -> Void, reveal: @escaping (EnginePeer.Id?, EnginePeer.Id?) -> Void, tap: @escaping (Int) -> Void) {
        self.context = context
        self.open = open
        self.remove = remove
        self.reveal = reveal
        self.tap = tap
    }
}

private enum PeerStable: Hashable {
    case empty
    case peer(EnginePeer.Id)
    case action(Int32)
}

private enum PeerEntry: ItemListNodeEntry {
    case empty(String)
    case peer(Int32, EnginePeer, String, Bool)
    case action(Int32, String, Bool)

    var section: ItemListSectionId {
        if case .action = self { return 1 }
        return 0
    }

    var stableId: PeerStable {
        switch self {
        case .empty: return .empty
        case let .peer(_, peer, _, _): return .peer(peer.id)
        case let .action(index, _, _): return .action(index)
        }
    }

    private var order: Int64 {
        switch self {
        case .empty: return 1
        case let .peer(index, _, _, _): return 1000 + Int64(index)
        case let .action(index, _, _): return 1_000_000_000 + Int64(index)
        }
    }

    static func <(lhs: PeerEntry, rhs: PeerEntry) -> Bool {
        lhs.order < rhs.order
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let args = arguments as! PeerArgs
        switch self {
        case let .empty(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: section)
        case let .peer(_, peer, removeTitle, revealed):
            return ItemListPeerItem(
                presentationData: presentationData,
                systemStyle: .glass,
                dateTimeFormat: PresentationDateTimeFormat(),
                nameDisplayOrder: .firstLast,
                context: args.context,
                peer: peer,
                height: .peerList,
                aliasHandling: .threatSelfAsSaved,
                presence: nil,
                text: .none,
                label: .none,
                editing: ItemListPeerItemEditing(editable: true, editing: false, revealed: revealed),
                revealOptions: ItemListPeerItemRevealOptions(options: [ItemListPeerItemRevealOption(type: .accent, title: removeTitle, action: { args.remove(peer.id) })]),
                switchValue: nil,
                enabled: true,
                selectable: true,
                sectionId: section,
                action: { args.open(peer) },
                setPeerIdWithRevealedOptions: { a, b in args.reveal(a, b) },
                removePeer: { id in args.remove(id) }
            )
        case let .action(index, title, destructive):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: destructive ? .destructive : .generic, alignment: .natural, sectionId: section, style: .blocks, action: { args.tap(Int(index)) })
        }
    }
}

func peerList(
    context: AccountContext,
    title: Signal<String, NoError>,
    empty: String,
    removeTitle: String,
    actions: [PeerAction] = [],
    ids: Signal<[Int64], NoError>,
    open: ((EnginePeer, ViewController?) -> Void)? = nil,
    remove: @escaping ([Int64]) -> Void
) -> ViewController {
    let weakController = Weak()
    let revealed = ValuePromise<EnginePeer.Id?>(nil, ignoreRepeated: true)
    let revealedNow = Atomic<EnginePeer.Id?>(value: nil)
    let idsNow = Atomic<[Int64]>(value: [])

    let args = PeerArgs(
        context: context,
        open: { peer in
            if let open {
                open(peer, weakController.value)
            } else {
                openChat(context, weakController.value, peer)
            }
        },
        remove: { id in
            if revealedNow.with({ $0 }) == id {
                let _ = revealedNow.modify { _ in nil }
                revealed.set(nil)
            }
            remove([id.toInt64()])
        },
        reveal: { id, from in
            let now = revealedNow.with { $0 }
            if (id == nil && from == now) || (id != nil && from == nil) {
                let _ = revealedNow.modify { _ in id }
                revealed.set(id)
            }
        },
        tap: { index in
            if index >= 0 && index < actions.count {
                actions[index].run(idsNow.with { $0 }, weakController.value)
            }
        }
    )

    let peers: Signal<([Int64], [EnginePeer.Id: EnginePeer?]), NoError> = ids
    |> mapToSignal { ids -> Signal<([Int64], [EnginePeer.Id: EnginePeer?]), NoError> in
        let _ = idsNow.modify { _ in ids }
        if ids.isEmpty { return .single((ids, [:])) }
        return context.engine.data.subscribe(EngineDataMap(ids.map { TelegramEngine.EngineData.Item.Peer.Peer(id: EnginePeer.Id($0)) }))
        |> map { found in (ids, found) }
    }

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, peers, revealed.get(), title)
    |> map { presentationData, found, revealedId, titleText -> (ItemListControllerState, (ItemListNodeState, Any)) in
        var entries: [PeerEntry] = []
        var count: Int32 = 0
        for id in found.0 {
            if let maybe = found.1[EnginePeer.Id(id)], let peer = maybe {
                entries.append(.peer(count, peer, removeTitle, revealedId == peer.id))
                count += 1
            }
        }
        if count == 0 { entries.append(.empty(empty)) }
        for (index, action) in actions.enumerated() where !(action.needsPeers && count == 0) {
            entries.append(.action(Int32(index), action.title, action.destructive))
        }
        let state = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(titleText), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let list = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: true)
        return (state, (list, args))
    }

    let controller = ItemListController(context: context, state: signal)
    weakController.value = controller
    return controller
}

public func skrChatsScreen(context: AccountContext) -> ViewController {
    let acc = context.account.peerId.toInt64()
    return peerList(
        context: context,
        title: .single(L("chat.hiddenChats")),
        empty: L("skr.noHidden"),
        removeTitle: L("skr.return"),
        actions: [PeerAction(title: L("skr.returnAll"), destructive: false, needsPeers: true, run: { ids, _ in
            SkrChats.shared.show(acc: acc, peers: ids)
        })],
        ids: changes { SkrChats.shared.ids(acc: acc).sorted() },
        remove: { SkrChats.shared.show(acc: acc, peers: $0) }
    )
}

public var skrAuthenticate: ((AccountContext, @escaping (Bool) -> Void) -> Void)?

public func skrOpen(context: AccountContext, push: @escaping (ViewController) -> Void) {
    if !Zamok.shared.hasCode {
        push(skrChatsScreen(context: context))
        return
    }
    skrAuthenticate?(context) { ok in
        if ok { push(skrChatsScreen(context: context)) }
    }
}

public func skrHide(context: AccountContext, peerId: EnginePeer.Id, controller: ViewController?) {
    SkrChats.shared.hide(acc: context.account.peerId.toInt64(), peers: [peerId.toInt64()])
    if let controller { skrToast(context: context, controller: controller) }
}

public func skrToast(context: AccountContext, controller: ViewController) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    weak var weakController: ViewController? = controller
    controller.present(UndoOverlayController(
        presentationData: presentationData,
        content: .info(title: nil, text: L("skr.chatHiddenTap"), timeout: 5.0, customUndoText: L("skr.list")),
        elevatedLayout: false,
        animateInAsReplacement: false,
        action: { action in
            if case .undo = action {
                skrOpen(context: context, push: { weakController?.push($0) })
            }
            return false
        }
    ), in: .current)
}

private final class FolderArgs {
    let tap: (Int64) -> Void
    let create: () -> Void

    init(tap: @escaping (Int64) -> Void, create: @escaping () -> Void) {
        self.tap = tap
        self.create = create
    }
}

private enum FolderEntry: ItemListNodeEntry {
    case header(String)
    case folder(Int32, Int64, String, String)
    case create(String)

    var section: ItemListSectionId {
        if case .create = self { return 1 }
        return 0
    }

    var stableId: Int32 {
        switch self {
        case .header: return 0
        case let .folder(index, _, _, _): return 1000 + index
        case .create: return 100000
        }
    }

    static func <(lhs: FolderEntry, rhs: FolderEntry) -> Bool {
        lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let args = arguments as! FolderArgs
        switch self {
        case let .header(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: section)
        case let .folder(_, id, title, label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: section, style: .blocks, action: { args.tap(id) }, titleMultiline: true)
        case let .create(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .natural, sectionId: section, style: .blocks, action: { args.create() })
        }
    }
}

public func skrFoldersScreen(context: AccountContext) -> ViewController {
    let acc = context.account.peerId.toInt64()
    let weakController = Weak()
    let args = FolderArgs(
        tap: { id in weakController.value?.push(skrFolderScreen(context: context, id: id)) },
        create: { skrNewFolder(context: context, controller: weakController.value) }
    )
    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, changes { SkrArhiv.shared.folders(acc: acc) })
    |> map { presentationData, folders -> (ItemListControllerState, (ItemListNodeState, Any)) in
        var entries: [FolderEntry] = [.header(L("chat.archiveFolders"))]
        for (index, folder) in folders.enumerated() {
            entries.append(.folder(Int32(index), folder.id, folder.name, "\(folder.peers.count)"))
        }
        entries.append(.create(L("chat.newFolder")))
        let state = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(L("chat.archiveFolders")), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let list = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: false)
        return (state, (list, args))
    }
    let controller = ItemListController(context: context, state: signal)
    weakController.value = controller
    return controller
}

public func skrFolderScreen(context: AccountContext, id: Int64) -> ViewController {
    let acc = context.account.peerId.toInt64()
    return peerList(
        context: context,
        title: changes { SkrArhiv.shared.folder(acc: acc, id: id)?.name ?? L("skr.archiveFolder") },
        empty: L("skr.noChatsFolder"),
        removeTitle: L("chat.remove"),
        actions: [
            PeerAction(title: L("skr.addChats"), destructive: false, needsPeers: false, run: { _, controller in
                controller?.push(folderPick(context: context, id: id))
            }),
            PeerAction(title: L("skr.rename"), destructive: false, needsPeers: false, run: { _, controller in
                guard let folder = SkrArhiv.shared.folder(acc: acc, id: id) else { return }
                dlgText(context, controller, title: L("skr.folderName"), value: folder.name, limit: 40) { text in
                    guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return }
                    SkrArhiv.shared.rename(acc: acc, id: id, name: text)
                }
            }),
            PeerAction(title: L("skr.deleteFolder"), destructive: true, needsPeers: false, run: { _, controller in
                weak var weakController = controller
                skrDeleteFolder(context: context, controller: controller, id: id, done: { weakController?.dismiss() })
            })
        ],
        ids: changes { SkrArhiv.shared.folder(acc: acc, id: id)?.peers ?? [] },
        remove: { gone in
            let rest = (SkrArhiv.shared.folder(acc: acc, id: id)?.peers ?? []).filter { !gone.contains($0) }
            SkrArhiv.shared.setPeers(acc: acc, id: id, peers: rest)
        }
    )
}

private final class PickArgs {
    let context: AccountContext
    let toggle: (EnginePeer.Id) -> Void

    init(context: AccountContext, toggle: @escaping (EnginePeer.Id) -> Void) {
        self.context = context
        self.toggle = toggle
    }
}

private enum PickEntry: ItemListNodeEntry {
    case header(String)
    case empty(String)
    case peer(Int32, EnginePeer, Bool)

    var section: ItemListSectionId { 0 }

    var stableId: Int32 {
        switch self {
        case .header: return 0
        case .empty: return 1
        case let .peer(index, _, _): return 1000 + index
        }
    }

    static func <(lhs: PickEntry, rhs: PickEntry) -> Bool {
        lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let args = arguments as! PickArgs
        switch self {
        case let .header(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: section)
        case let .empty(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: section)
        case let .peer(_, peer, selected):
            return ItemListPeerItem(
                presentationData: presentationData,
                systemStyle: .glass,
                dateTimeFormat: PresentationDateTimeFormat(),
                nameDisplayOrder: .firstLast,
                context: args.context,
                peer: peer,
                height: .peerList,
                aliasHandling: .threatSelfAsSaved,
                presence: nil,
                text: .none,
                label: .none,
                editing: ItemListPeerItemEditing(editable: false, editing: false, revealed: false),
                switchValue: ItemListPeerItemSwitch(value: selected, style: .check),
                enabled: true,
                selectable: true,
                sectionId: section,
                action: { args.toggle(peer.id) },
                setPeerIdWithRevealedOptions: { _, _ in },
                removePeer: { _ in },
                toggleUpdated: { _ in args.toggle(peer.id) }
            )
        }
    }
}

private func folderPick(context: AccountContext, id: Int64) -> ViewController {
    let acc = context.account.peerId.toInt64()
    let args = PickArgs(context: context, toggle: { peerId in
        let value = peerId.toInt64()
        var peers = SkrArhiv.shared.folder(acc: acc, id: id)?.peers ?? []
        if let i = peers.firstIndex(of: value) { peers.remove(at: i) } else { peers.append(value) }
        SkrArhiv.shared.setPeers(acc: acc, id: id, peers: peers)
    })

    let archived: Signal<[EnginePeer], NoError> = context.engine.messages.chatList(group: .archive, count: 1000)
    |> take(1)
    |> map { list in list.items.compactMap { $0.renderedPeer.peer } }

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, archived, changes { SkrArhiv.shared.folder(acc: acc, id: id)?.peers ?? [] })
    |> map { presentationData, peers, selected -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let chosen = Set(selected)
        var entries: [PickEntry] = [.header(L("skr.archivedChats"))]
        var seen = Set<Int64>()
        var index: Int32 = 0
        for peer in peers where seen.insert(peer.id.toInt64()).inserted {
            entries.append(.peer(index, peer, chosen.contains(peer.id.toInt64())))
            index += 1
        }
        if index == 0 { entries.append(.empty(L("skr.noChats"))) }
        let state = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(L("skr.addChats")), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let list = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: false)
        return (state, (list, args))
    }
    return ItemListController(context: context, state: signal)
}

private func skrDeleteFolder(context: AccountContext, controller: ViewController?, id: Int64, done: @escaping () -> Void) {
    let acc = context.account.peerId.toInt64()
    guard let folder = SkrArhiv.shared.folder(acc: acc, id: id) else { return }
    dlgYesNo(context, controller, title: L("skr.deleteFolder2", folder.name), text: L("skr.chatsStay"), ok: L("zvonok.delete"), destructive: true) {
        SkrArhiv.shared.remove(acc: acc, id: id)
        done()
    }
}

public func skrNewFolder(context: AccountContext, controller: ViewController?) {
    let acc = context.account.peerId.toInt64()
    dlgText(context, controller, title: L("skr.folderName"), value: nil, limit: 40) { [weak controller] text in
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return }
        let folder = SkrArhiv.shared.create(acc: acc, name: text)
        controller?.push(skrFolderScreen(context: context, id: folder.id))
    }
}

public func skrFolderMenu(context: AccountContext, controller: ViewController?, id: Int64) {
    let acc = context.account.peerId.toInt64()
    guard let folder = SkrArhiv.shared.folder(acc: acc, id: id) else { return }
    dlgChoice(context, controller, title: folder.name, options: [
        (title: L("zvonok.edit"), value: 0),
        (title: L("chat.markAll"), value: 1),
        (title: L("skr.deleteFolder"), value: 2)
    ]) { [weak controller] value in
        switch value {
        case 0:
            controller?.push(skrFolderScreen(context: context, id: id))
        case 1:
            let peers = (SkrArhiv.shared.folder(acc: acc, id: id)?.peers ?? []).map { EnginePeer.Id($0) }
            if !peers.isEmpty {
                let _ = context.engine.messages.togglePeersUnreadMarkInteractively(peerIds: peers, setToValue: false).startStandalone()
            }
        default:
            skrDeleteFolder(context: context, controller: controller, id: id, done: {})
        }
    }
}

public func skrPickFolder(context: AccountContext, peerId: EnginePeer.Id, controller: ViewController?) {
    let acc = context.account.peerId.toInt64()
    let folders = SkrArhiv.shared.folders(acc: acc)
    var options = folders.enumerated().map { (title: $0.element.name, value: $0.offset) }
    options.append((title: L("chat.newFolder"), value: -2))
    dlgChoice(context, controller, title: L("skr.archiveFolder"), options: options) { value in
        if value == -2 {
            dlgText(context, controller, title: L("skr.folderName"), value: nil, limit: 40) { text in
                guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return }
                let folder = SkrArhiv.shared.create(acc: acc, name: text)
                SkrArhiv.shared.add(acc: acc, id: folder.id, peers: [peerId.toInt64()])
            }
        } else if value >= 0 && value < folders.count {
            SkrArhiv.shared.add(acc: acc, id: folders[value].id, peers: [peerId.toInt64()])
        }
    }
}

public func skrUnfolder(context: AccountContext, peerId: EnginePeer.Id) {
    SkrArhiv.shared.removeFromAll(acc: context.account.peerId.toInt64(), peers: [peerId.toInt64()])
}

public func skrInFolder(context: AccountContext, peerId: EnginePeer.Id) -> Bool {
    !SkrArhiv.shared.folders(acc: context.account.peerId.toInt64(), containing: peerId.toInt64()).isEmpty
}
