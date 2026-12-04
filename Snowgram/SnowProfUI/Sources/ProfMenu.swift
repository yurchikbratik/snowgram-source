/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import ContextUI
import TelegramPresentationData
import SnowSettings

public func profMenuShows(_ on: Bool) -> Bool {
    !SnowSettings.shared.cmTgCustom || on
}

public func profFilterMenu(_ items: [ContextMenuItem], strings: PresentationStrings) -> [ContextMenuItem] {
    let s = SnowSettings.shared
    if !s.cmTgCustom && !s.hideGifts {
        return items
    }
    var hidden = Set<String>()
    if s.hideGifts {
        hidden.insert(strings.Profile_SendGift)
    }
    let rules: [(Bool, [String])] = [
        (s.cmTgCall, [strings.PeerInfo_ButtonCall]),
        (s.cmTgSearch, [strings.ChatSearch_SearchPlaceholder]),
        (s.cmTgWallpaper, [strings.UserInfo_ChangeWallpaper]),
        (s.cmTgAutoDel, [strings.PeerInfo_EnableAutoDelete, strings.PeerInfo_AdjustAutoDelete]),
        (s.cmTgSharing, [strings.PeerInfo_DisableSharing, strings.PeerInfo_EnableSharing]),
        (s.cmTgClear, [strings.PeerInfo_ClearMessages]),
        (s.cmTgBlock, [strings.Conversation_BlockUser]),
        (s.cmTgGift, [strings.Profile_SendGift]),
        (s.cmTgShare, [strings.Profile_ShareContactButton]),
        (s.cmTgSecret, [strings.UserInfo_StartSecretChat]),
        (s.cmTgTranslate, [strings.Conversation_ContextMenuTranslate]),
        (s.cmTgStats, [strings.ChannelInfo_Stats]),
        (s.cmTgMoney, [strings.Wallet_SendMoney]),
        (s.cmTgLeave, [strings.Channel_LeaveChannel, strings.Group_LeaveGroup])
    ]
    for (on, titles) in rules where !profMenuShows(on) {
        hidden.formUnion(titles)
    }
    if hidden.isEmpty {
        return items
    }
    var out: [ContextMenuItem] = []
    for item in items {
        switch item {
        case let .action(action):
            if !hidden.contains(action.text) {
                out.append(item)
            }
        case .separator:
            if let last = out.last, case .separator = last { continue }
            if out.isEmpty { continue }
            out.append(item)
        case .custom:
            out.append(item)
        }
    }
    if let last = out.last, case .separator = last {
        out.removeLast()
    }
    return out
}
