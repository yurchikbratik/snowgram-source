import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramUIPreferences
import AccountContext
import SnowSkr
import SnowZamok
import SnowList
import SnowListUI
import SnowSettings

func snowLocked(_ peerId: EnginePeer.Id) -> Bool {
    Zamok.shared.needsUnlock(peerId.toInt64())
}

func snowHidden(accountPeerId: EnginePeer.Id, peerId: EnginePeer.Id) -> Bool {
    SkrChats.shared.has(acc: accountPeerId.toInt64(), peer: peerId.toInt64())
}

func snowTitle(peer: EnginePeer?, fallback: String, accountPeerId: EnginePeer.Id) -> String {
    guard SnowSettings.shared.showUsername, let peer, peer.id != accountPeerId, let name = peer.addressName, !name.isEmpty else {
        return fallback
    }
    return "@" + name
}

func snowListsChanged() -> Signal<Void, NoError> {
    return Signal { subscriber in
        let token = SkrChats.shared.observe { subscriber.putNext(Void()) }
        return ActionDisposable { SkrChats.shared.stopObserving(token) }
    }
}

func snowArchiveFilter(accountPeerId: EnginePeer.Id, mode: ChatListNodeMode, chatListLocation: ChatListControllerLocation) -> Set<Int64>? {
    guard case .chatList = mode, chatListLocation == .chatList(groupId: .archive) else { return nil }
    return SkrArhiv.shared.activeFilter(acc: accountPeerId.toInt64())
}

func snowStories(_ value: EngineStorySubscriptions, accountPeerId: EnginePeer.Id) -> EngineStorySubscriptions {
    let acc = accountPeerId.toInt64()
    if !SkrChats.shared.any(acc: acc) { return value }
    let items = value.items.filter { !SkrChats.shared.has(acc: acc, peer: $0.peer.id.toInt64()) }
    if items.count == value.items.count { return value }
    return EngineStorySubscriptions(accountItem: value.accountItem, items: items, hasMoreToken: value.hasMoreToken)
}

func snowFilteredGroup(_ item: EngineChatList.GroupItem, accountPeerId: EnginePeer.Id) -> EngineChatList.GroupItem? {
    let acc = accountPeerId.toInt64()
    if !SkrChats.shared.any(acc: acc) { return item }
    var unread = 0
    let items = item.items.filter { entry in
        if SkrChats.shared.has(acc: acc, peer: entry.peer.peerId.toInt64()) {
            if entry.isUnread { unread += 1 }
            return false
        }
        return true
    }
    var top = item.topMessage
    if let message = top, SkrChats.shared.has(acc: acc, peer: message.id.peerId.toInt64()) {
        top = nil
    }
    if items.isEmpty && !item.items.isEmpty && item.items.count < 8 { return nil }
    if items.count == item.items.count && top === item.topMessage { return item }
    return EngineChatList.GroupItem(id: item.id, topMessage: top, items: items, unreadCount: max(0, item.unreadCount - unread))
}

func snowHiddenIds(accountPeerId: EnginePeer.Id) -> Signal<[EnginePeer.Id], NoError> {
    let acc = accountPeerId.toInt64()
    let ids = Signal<[Int64], NoError> { subscriber in
        subscriber.putNext(SkrChats.shared.ids(acc: acc).sorted())
        let token = SkrChats.shared.observe { subscriber.putNext(SkrChats.shared.ids(acc: acc).sorted()) }
        return ActionDisposable { SkrChats.shared.stopObserving(token) }
    }
    return ids
    |> distinctUntilChanged
    |> map { $0.map { EnginePeer.Id($0) } }
}
