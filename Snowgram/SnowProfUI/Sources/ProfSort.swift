import Foundation
import UIKit
import Display
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import AccountContext
import LocalizedPeerData
import SnowProf
import SnowSettings
import SnowStrings

public enum ProfSort: Int, CaseIterable {
    case standard, alphabet, lastSeen, newest, oldest, premium, deleted

    static var session: ProfSort?

    static var stored: ProfSort {
        let v = ProfSort(rawValue: SnowSettings.shared.memberSort) ?? .standard
        return v.filters ? .standard : v
    }

    public static var current: ProfSort {
        session ?? stored
    }

    public var title: String {
        switch self {
        case .standard: return L("lok.telegram")
        case .alphabet: return L("chat.alphabetical")
        case .lastSeen: return L("chat.lastSeen")
        case .newest: return L("chat.newestAccounts")
        case .oldest: return L("chat.oldestAccounts")
        case .premium: return L("chat.premiumOnly")
        case .deleted: return L("chat.deletedAccounts")
        }
    }

    public var filters: Bool { self == .premium || self == .deleted }

    public static let autoLoadLimit = 1000
}

public func profSortMembers<T>(_ items: [T], strings: PresentationStrings, nameOrder: PresentationPersonNameOrder, peer: (T) -> EnginePeer, presence: (T) -> TelegramUserPresence?) -> [T] {
    switch ProfSort.current {
    case .standard:
        return items
    case .premium:
        return items.filter { peer($0).isPremium }
    case .deleted:
        return items.filter { item in
            let p = peer(item)
            if case .user = p { return p.isDeleted }
            return false
        }
    case .alphabet:
        let titles = items.map { peer($0).displayTitle(strings: strings, displayOrder: nameOrder) }
        return items.indices.sorted { l, r in
            let res = titles[l].localizedCaseInsensitiveCompare(titles[r])
            return res == .orderedSame ? l < r : res == .orderedAscending
        }.map { items[$0] }
    case .lastSeen:
        return items.indices.sorted { l, r in
            let ls: UserPresenceStatus = presence(items[l])?.status ?? UserPresenceStatus.none
            let rs: UserPresenceStatus = presence(items[r])?.status ?? UserPresenceStatus.none
            return ls != rs ? ls > rs : l < r
        }.map { items[$0] }
    case .newest, .oldest:
        let seconds: [Int64] = items.map { item in
            let p = peer(item)
            guard case .user = p else { return 0 }
            return ProfVozrast.ocenka(userId: p.id.id._internalGetInt64Value())?.seconds ?? 0
        }
        let newest = ProfSort.current == .newest
        return items.indices.sorted { l, r in
            if seconds[l] != seconds[r] {
                if seconds[l] == 0 { return false }
                if seconds[r] == 0 { return true }
                return newest ? seconds[l] > seconds[r] : seconds[l] < seconds[r]
            }
            return l < r
        }.map { items[$0] }
    }
}

public func profChooseSort(context: AccountContext, controller: ViewController?, changed: @escaping () -> Void) {
    let pd = context.sharedContext.currentPresentationData.with { $0 }
    let sheet = ActionSheetController(presentationData: pd)
    var items: [ActionSheetItem] = [ActionSheetTextItem(title: L("chat.orderMembers"))]
    let current = ProfSort.current
    for mode in ProfSort.allCases {
        items.append(ActionSheetButtonItem(title: (mode == current ? "\u{2713} " : "") + mode.title, color: .accent, action: { [weak sheet] in
            sheet?.dismissAnimated()
            if mode == ProfSort.current { return }
            if mode.filters {
                ProfSort.session = mode
                SnowSettings.shared.memberSort = ProfSort.stored.rawValue
            } else {
                ProfSort.session = nil
                SnowSettings.shared.memberSort = mode.rawValue
            }
            changed()
        }))
    }
    sheet.setItemGroups([
        ActionSheetItemGroup(items: items),
        ActionSheetItemGroup(items: [ActionSheetButtonItem(title: L("sess.cancel"), color: .accent, font: .bold, action: { [weak sheet] in
            sheet?.dismissAnimated()
        })])
    ])
    controller?.present(sheet, in: .window(.root))
}
