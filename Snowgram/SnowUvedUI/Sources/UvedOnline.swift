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
import UserNotifications
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import LocalizedPeerData
import SnowUved
import SnowSkr
import SnowZamok
import SnowSettings
import SnowStrings

private final class UvedOnline {
    static let shared = UvedOnline()

    private var started = false
    private var accountsDisposable: Disposable?
    private var contexts: [Int64: AccountContext] = [:]
    private var watchers: [Int64: Disposable] = [:]
    private var ids: [Int64] = []
    private var accUntil: [String: Int32] = [:]
    private var sessUntil: [Int64: Int32] = [:]
    private var quietUntil: Double = 0

    func start(sharedContext: SharedAccountContext) {
        if started { return }
        started = true
        quietUntil = Date().timeIntervalSince1970 + 15
        let _ = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main, using: { _ in
            UvedOnline.shared.quietUntil = Date().timeIntervalSince1970 + 15
        })
        accountsDisposable = (sharedContext.activeAccountContexts
        |> deliverOnMainQueue).startStrict(next: { [weak self] value in
            guard let self else { return }
            var contexts: [Int64: AccountContext] = [:]
            for (id, context, _) in value.accounts {
                contexts[id.int64] = context
            }
            let same = contexts.count == self.contexts.count && contexts.allSatisfy { self.contexts[$0.key] === $0.value }
            if !same {
                self.contexts = contexts
                self.rebuild()
            }
        })
        SnowSettings.shared.observe { key in
            if key == "uvedOnlineIds" || key.isEmpty {
                Queue.mainQueue().async {
                    UvedOnline.shared.rebuild()
                }
            }
        }
    }

    private func rebuild() {
        watchers.values.forEach { $0.dispose() }
        watchers.removeAll()
        ids = Uved.onlineIds
        if ids.isEmpty { return }
        let peerIds = ids.map { EnginePeer.Id($0) }
        for (key, context) in contexts {
            let accountId = context.account.id
            let acc = context.account.peerId.toInt64()
            watchers[key] = (context.engine.data.subscribe(
                EngineDataMap(peerIds.map { TelegramEngine.EngineData.Item.Peer.Presence(id: $0) }),
                EngineDataMap(peerIds.map { TelegramEngine.EngineData.Item.Peer.Peer(id: $0) })
            )
            |> deliverOnMainQueue).startStrict(next: { [weak self] presences, peers in
                self?.update(key: key, acc: acc, accountId: accountId, presences: presences, peers: peers)
            })
        }
    }

    private func update(key: Int64, acc: Int64, accountId: AccountRecordId, presences: [EnginePeer.Id: EnginePeer.Presence?], peers: [EnginePeer.Id: EnginePeer?]) {
        let now = Int32(Date().timeIntervalSince1970)
        for (peerId, presence) in presences {
            guard let presence else { continue }
            let user = peerId.toInt64()
            if !ids.contains(user) { continue }
            var until: Int32 = 0
            if case let .present(online) = presence.status, online > now {
                until = online
            }
            let k = "\(key):\(user)"
            let prev = accUntil[k]
            accUntil[k] = until
            if until == 0 { continue }
            let sess = sessUntil[user] ?? 0
            if let prev, prev <= now, sess <= now, Date().timeIntervalSince1970 >= quietUntil, !SkrMute.isOn(acc: acc), !SkrChats.shared.has(acc: acc, peer: user) {
                var name = ""
                if let p = peers[peerId], let peer = p, !SnowSettings.shared.uvedSkrText, !Zamok.shared.isLocked(user) {
                    name = peer.compactDisplayTitle
                    if name.isEmpty { name = peer.debugDisplayTitle }
                }
                post(accountId: accountId, peerId: peerId, name: name)
            }
            sessUntil[user] = max(sess, until)
        }
    }

    private func post(accountId: AccountRecordId, peerId: EnginePeer.Id, name: String) {
        let content = UNMutableNotificationContent()
        content.body = (name.isEmpty ? L("udl.someone") : name) + L("uved.online")
        content.sound = UNNotificationSound.default
        content.threadIdentifier = "snowgram.online"
        content.categoryIdentifier = "snowgram.online"
        content.userInfo = [
            "snowgramOnline": true,
            "peerId": peerId.toInt64(),
            "accountId": accountId.int64
        ]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "snowgram.online." + UUID().uuidString, content: content, trigger: nil), withCompletionHandler: nil)
    }
}

public func uvedOnlineAttach(context: AccountContext) {
    UvedOnline.shared.start(sharedContext: context.sharedContext)
}

public func uvedOnlinePicker(context: AccountContext, done: @escaping () -> Void) -> ViewController {
    let selected = Set(Uved.onlineIds.map { EnginePeer.Id($0) })
    let controller = context.sharedContext.makeContactMultiselectionController(ContactMultiselectionControllerParams(
        context: context,
        mode: .chatSelection(ContactMultiselectionControllerMode.ChatSelection(
            title: L("uved.notifyOnline"),
            searchPlaceholder: L("settings.search"),
            selectedChats: selected,
            additionalCategories: ContactMultiselectionControllerAdditionalCategories(categories: [], selectedCategories: Set()),
            chatListFilters: nil,
            displayPresence: true,
            onlyUsers: true,
            disableChannels: true,
            disableBots: true
        )),
        filters: [.excludeSelf],
        alwaysEnabled: true
    ))
    controller.navigationPresentation = .modal
    let acc = context.account.peerId
    let _ = (controller.result
    |> take(1)
    |> deliverOnMainQueue).startStandalone(next: { [weak controller] result in
        guard case let .result(peerIds, _) = result else {
            controller?.dismiss()
            return
        }
        var ids: [Int64] = []
        for item in peerIds {
            if case let .peer(id) = item, id.namespace == Namespaces.Peer.CloudUser, id != acc {
                ids.append(id.toInt64())
            }
        }
        Uved.onlineIds = ids
        controller?.dismiss()
        done()
    })
    return controller
}
