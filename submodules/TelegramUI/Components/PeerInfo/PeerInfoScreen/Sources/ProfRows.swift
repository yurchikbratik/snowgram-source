import Foundation
import UIKit
import Display
import AsyncDisplayKit
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import TelegramStringFormatting
import PresentationDataUtils
import UndoUI
import PeerInfoPaneNode
import PeerInfoVisualMediaPaneNode
import SnowProf
import SnowProfUI
import SnowSettings
import SnowStrings

final class ProfExpansion {
    enum Row {
        case otvet
    }

    static let shared = ProfExpansion()

    private weak var owner: PeerInfoInteraction?
    private var peerId: EnginePeer.Id?
    private var rows = Set<Row>()

    func isOpen(_ row: Row, peerId: EnginePeer.Id, interaction: PeerInfoInteraction) -> Bool {
        owner === interaction && self.peerId == peerId && rows.contains(row)
    }

    func toggle(_ row: Row, peerId: EnginePeer.Id, interaction: PeerInfoInteraction) {
        if owner !== interaction || self.peerId != peerId {
            owner = interaction
            self.peerId = peerId
            rows.removeAll()
        }
        if rows.contains(row) {
            rows.remove(row)
        } else {
            rows.insert(row)
        }
    }
}

private func copyRow(id: AnyHashable, text: String, presentationData: PresentationData, interaction: PeerInfoInteraction) -> PeerInfoScreenItem {
    PeerInfoScreenLabeledValueItem(id: id, label: "ID", text: text, textColor: .accent, action: { _, _ in
        UIPasteboard.general.string = text
        interaction.getController()?.present(UndoOverlayController(presentationData: presentationData, content: .copy(text: L("lok.idCopied")), elevatedLayout: false, animateInAsReplacement: false, action: { _ in false }), in: .current)
    }, requestLayout: { interaction.requestLayout($0) })
}

private func row(_ id: AnyHashable, _ label: String, _ text: String, _ interaction: PeerInfoInteraction) -> PeerInfoScreenItem {
    PeerInfoScreenLabeledValueItem(id: id, label: label, text: text, textColor: .primary, action: nil, requestLayout: { interaction.requestLayout($0) })
}

private func dcText(_ photo: [TelegramMediaImageRepresentation], fallback: Int) -> String {
    var dc = photo.lazy.compactMap { ($0.resource as? CloudPeerPhotoSizeMediaResource)?.datacenterId }.first ?? 0
    if dc <= 0 { dc = fallback }
    switch dc {
    case 1, 3: return "DC\(dc), Miami, US"
    case 2, 4: return "DC\(dc), Amsterdam, NL"
    case 5: return "DC5, Singapore, SG"
    default: return dc > 0 ? "DC\(dc)" : "?"
    }
}

func profUserItems(context: AccountContext, presentationData: PresentationData, interaction: PeerInfoInteraction, user: TelegramUser, isContact: Bool, groupId: EnginePeer.Id?) -> [PeerInfoScreenItem] {
    let s = SnowSettings.shared
    let isSelf = user.id == context.account.peerId
    let userId = user.id.id._internalGetInt64Value()
    let acc = context.account.peerId.toInt64()
    var items: [PeerInfoScreenItem] = []
    if s.profId {
        items.append(copyRow(id: 11001, text: "\(userId)", presentationData: presentationData, interaction: interaction))
    }
    if s.profDc {
        items.append(row(11002, "DC", dcText(user.photo, fallback: isSelf ? context.account.network.datacenterId : 0), interaction))
    }
    if !isSelf && s.profContact && user.botInfo == nil {
        items.append(row(11003, L("udl.contact"), isContact ? L("lok.contacts") : L("lok.notContacts"), interaction))
    }
    if s.profReg && user.botInfo == nil {
        items.append(row(11004, L("lok.approximateAccount"), ProfVozrast.text(userId: userId) ?? "?", interaction))
    }
    if !isSelf && s.replyTime && user.botInfo == nil {
        if !ProfOtvet.fresh(acc: acc, peer: user.id.toInt64()) {
            profLoadOtvet(context: context, peer: user.id)
        }
        if let stats = ProfOtvet.cached(acc: acc, peer: user.id.toInt64()) {
            var name = EnginePeer(user).compactDisplayTitle
            if name.isEmpty {
                name = EnginePeer(user).displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
            }
            let theirs = ProfOtvet.theirsText(stats, name: name)
            let mine = ProfOtvet.mineText(stats)
            if let first = theirs ?? mine {
                let peerId = user.id
                let canOpen = theirs != nil && mine != nil
                let open = canOpen && ProfExpansion.shared.isOpen(.otvet, peerId: peerId, interaction: interaction)
                var text = first
                if open, let mine {
                    text += "\n" + mine
                }
                let toggle: (() -> Void)? = canOpen ? { [weak interaction] in
                    guard let interaction else { return }
                    ProfExpansion.shared.toggle(.otvet, peerId: peerId, interaction: interaction)
                    interaction.requestLayout(true)
                } : nil
                var action: ((ASDisplayNode, Promise<Bool>?) -> Void)?
                if let toggle {
                    action = { _, _ in toggle() }
                }
                items.append(PeerInfoScreenLabeledValueItem(id: 11012, label: L("settings.averageReply"), rightLabel: open ? L("lok.hide") : nil, text: text, textColor: .primary, textBehavior: .multiLine(maxLines: 2, enabledEntities: []), icon: canOpen && !open ? .profDisclosure : nil, action: action, iconAction: toggle, requestLayout: { interaction.requestLayout($0) }))
            }
            if let hours = ProfOtvet.hoursText(stats, twelveHour: presentationData.dateTimeFormat.timeFormat == .regular) {
                items.append(row(11013, L("lok.usuallyWrites"), hours, interaction))
            }
        }
    }
    if !isSelf && s.profLastMsg {
        items.append(PeerInfoScreenLabeledValueItem(id: 11008, label: L("lok.lastMessage"), text: L("lok.go"), textColor: .accent, action: { [weak interaction] _, _ in
            guard let nav = interaction?.getController()?.navigationController as? NavigationController else { return }
            profOpenLastMessage(context: context, nav: nav, user: .user(user), group: groupId)
        }, requestLayout: { interaction.requestLayout($0) }))
    }
    if !isSelf, s.profJoin, let groupId, user.botInfo == nil {
        if let joined = ProfJoins.cached(context: context, chat: groupId, user: user.id) {
            items.append(row(11009, joined.broadcast ? L("lok.joinedChannel") : L("lok.joinedGroup"), ProfDaty.format(joined.date, time: true), interaction))
        } else {
            ProfJoins.load(context: context, chat: groupId, user: user.id)
        }
    }
    return items
}

func profChatItems(context: AccountContext, presentationData: PresentationData, interaction: PeerInfoInteraction, peer: EnginePeer?) -> [PeerInfoScreenItem] {
    let s = SnowSettings.shared
    var items: [PeerInfoScreenItem] = []
    if s.profJoin, case let .channel(channel) = peer, case .member = channel.participationStatus {
        let joined = ProfDaty.get(acc: context.account.peerId.toInt64(), chat: channel.id.toInt64())
        if joined > 0 {
            var label = L("lok.youJoinedGroup")
            if case .broadcast = channel.info {
                label = L("lok.youJoined")
            }
            items.append(row(11007, label, ProfDaty.format(joined), interaction))
        } else {
            profLoadJoinDate(context: context, chat: channel.id)
        }
    } else if s.profJoin, case let .legacyGroup(group) = peer, case .Member = group.membership {
        if let joined = ProfJoins.cached(context: context, chat: group.id, user: context.account.peerId) {
            items.append(row(11007, L("lok.youJoinedGroup"), ProfDaty.format(joined.date, time: true), interaction))
        } else {
            ProfJoins.load(context: context, chat: group.id, user: context.account.peerId)
        }
    }
    var idText: String?
    var photo: [TelegramMediaImageRepresentation] = []
    if case let .channel(channel) = peer {
        idText = "-100\(channel.id.id._internalGetInt64Value())"
        photo = channel.photo
    } else if case let .legacyGroup(group) = peer {
        idText = "-\(group.id.id._internalGetInt64Value())"
        photo = group.photo
    }
    if let idText {
        if s.profId {
            items.append(copyRow(id: 11010, text: idText, presentationData: presentationData, interaction: interaction))
        }
        if s.profDc {
            items.append(row(11011, "DC", dcText(photo, fallback: 0), interaction))
        }
    }
    if s.udlMoiGrup, let chatId = ProfMoi.chatId(peer) {
        if let progress = ProfMoi.progress(context: context, peerId: chatId) {
            items.append(PeerInfoScreenLabeledValueItem(id: 11014, label: L("prof.myMessages"), text: L("prof.deleted", progress.deleted, max(progress.total, progress.deleted)), textColor: .primary, icon: .profTrash, action: nil, iconAction: { [weak interaction] in
                if let interaction { askStop(context: context, interaction: interaction, chatId: chatId) }
            }, requestLayout: { interaction.requestLayout($0) }))
        } else if let count = ProfMoi.count(context: context, peerId: chatId) {
            items.append(PeerInfoScreenLabeledValueItem(id: 11014, label: L("prof.myMessages"), text: "\(count)", textColor: .primary, icon: count > 0 ? .profTrash : nil, action: nil, iconAction: count > 0 ? { [weak interaction] in
                if let interaction { askDelete(context: context, interaction: interaction, chatId: chatId) }
            } : nil, requestLayout: { interaction.requestLayout($0) }))
        }
    }
    return items
}

private func askDelete(context: AccountContext, interaction: PeerInfoInteraction, chatId: EnginePeer.Id) {
    guard let controller = interaction.getController() else { return }
    controller.present(textAlertController(context: context, title: nil, text: L("prof.deleteAll"), actions: [
        TextAlertAction(type: .genericAction, title: L("sess.cancel"), action: {}),
        TextAlertAction(type: .destructiveAction, title: L("zvonok.delete"), action: { [weak controller] in
            ProfMoi.deleteAll(context: context, peerId: chatId, completion: { [weak controller] deleted, end in
                let text: String
                switch end {
                case .stopped: text = L("chat.stopped") + " \(deleted)"
                case .failed: text = L("prof.notEverything") + " \(deleted)"
                case .done: text = L("zvonok.removed", deleted)
                }
                guard let controller else { return }
                let pd = context.sharedContext.currentPresentationData.with { $0 }
                controller.present(UndoOverlayController(presentationData: pd, content: .succeed(text: text, timeout: nil, customUndoText: nil), action: { _ in false }), in: .current)
            })
        })
    ]), in: .window(.root))
}

private func askStop(context: AccountContext, interaction: PeerInfoInteraction, chatId: EnginePeer.Id) {
    interaction.getController()?.present(textAlertController(context: context, title: nil, text: L("prof.stopDeleting"), actions: [
        TextAlertAction(type: .genericAction, title: L("sess.cancel"), action: {}),
        TextAlertAction(type: .destructiveAction, title: L("chat.stop"), action: {
            ProfMoi.stop(context: context, peerId: chatId)
        })
    ]), in: .window(.root))
}

private var tintCache: (base: PresentationData, color: UIColor, value: PresentationData)?

private func coverColor(context: AccountContext, peer: EnginePeer?, dark: Bool) -> UIColor? {
    guard let peer else { return nil }
    if let status = peer.emojiStatus, case let .starGift(_, _, _, _, _, _, outerColor, _, _) = status.content {
        return UIColor(rgb: UInt32(bitPattern: outerColor))
    }
    if let color = peer.effectiveProfileColor {
        return context.peerNameColors.getProfile(color, dark: dark).main
    }
    return nil
}

private func tinted(_ base: PresentationData, color: UIColor) -> PresentationData {
    let theme = base.theme
    if let tintCache, tintCache.base === base, tintCache.color.isEqual(color) {
        return tintCache.value
    }
    let card = UIColor(white: 0.0, alpha: 0.22).blendOver(background: color)
    let list = theme.list.withUpdated(
        blocksBackgroundColor: color,
        plainBackgroundColor: color,
        itemPrimaryTextColor: .white,
        itemSecondaryTextColor: UIColor(white: 1.0, alpha: 0.65).blendOver(background: card),
        itemAccentColor: .white,
        itemHighlightedColor: UIColor(white: 1.0, alpha: 0.12).blendOver(background: card),
        itemBlocksBackgroundColor: card,
        itemHighlightedBackgroundColor: UIColor(white: 0.0, alpha: 0.12).blendOver(background: card),
        itemBlocksSeparatorColor: UIColor(white: 1.0, alpha: 0.14).blendOver(background: card),
        disclosureArrowColor: UIColor(white: 1.0, alpha: 0.5).blendOver(background: card),
        sectionHeaderTextColor: UIColor(white: 1.0, alpha: 0.75).blendOver(background: color),
        freeTextColor: UIColor(white: 1.0, alpha: 0.75).blendOver(background: color)
    )
    let chatList = theme.chatList.withUpdated(
        backgroundColor: color,
        itemSeparatorColor: list.itemBlocksSeparatorColor,
        itemBackgroundColor: card,
        pinnedItemBackgroundColor: card,
        itemHighlightedBackgroundColor: list.itemHighlightedBackgroundColor,
        pinnedItemHighlightedBackgroundColor: list.itemHighlightedBackgroundColor,
        itemSelectedBackgroundColor: list.itemHighlightedBackgroundColor,
        titleColor: .white,
        secretTitleColor: .white,
        dateTextColor: list.itemSecondaryTextColor,
        authorNameColor: .white,
        messageTextColor: list.itemSecondaryTextColor,
        messageHighlightedTextColor: .white,
        checkmarkColor: .white,
        pendingIndicatorColor: list.itemSecondaryTextColor,
        muteIconColor: list.itemSecondaryTextColor,
        sectionHeaderFillColor: color,
        sectionHeaderTextColor: list.sectionHeaderTextColor,
        secretIconColor: .white
    )
    let t = PresentationTheme(name: theme.name, index: theme.index, referenceTheme: theme.referenceTheme, overallDarkAppearance: theme.overallDarkAppearance, intro: theme.intro, passcode: theme.passcode, rootController: theme.rootController, list: list, chatList: chatList, chat: theme.chat, actionSheet: theme.actionSheet, contextMenu: theme.contextMenu, inAppNotification: theme.inAppNotification, chart: theme.chart, preview: theme.preview)
    let value = base.withUpdated(theme: t)
    tintCache = (base, color, value)
    return value
}

private final class ObserverBox {
    var settings: Int?
    var epoch: NSObjectProtocol?
}

extension PeerInfoScreenNode {
    var profPresentationData: PresentationData {
        if isSettings || state.isEditing || !SnowSettings.shared.profColorFull {
            return presentationData
        }
        guard let color = coverColor(context: context, peer: data?.peer, dark: presentationData.theme.overallDarkAppearance) else {
            return presentationData
        }
        return tinted(presentationData, color: color)
    }

    func profStartObserving() {
        let box = ObserverBox()
        box.epoch = NotificationCenter.default.addObserver(forName: ProfEpoch.didChange, object: nil, queue: .main) { [weak self] _ in
            guard let self else {
                if let token = box.epoch {
                    NotificationCenter.default.removeObserver(token)
                    box.epoch = nil
                }
                return
            }
            self.headerNode.requestUpdateLayout?(false)
        }
        box.settings = SnowSettings.shared.observe { [weak self] k in
            guard let self else {
                if let id = box.settings {
                    SnowSettings.shared.stopObserving(id)
                }
                return
            }
            if k.hasPrefix("prof") || k.hasPrefix("hideProfile") || k == "replyTime" || k == "udlMoiGrup" || k == "hideStars" || k == "hideWallet" || k == "hideGifts" {
                self.headerNode.requestUpdateLayout?(false)
            }
        }
    }

    func profVseRun(key: PeerInfoPaneKey, forward: Bool) {
        let kind: ProfVseKind
        var tags: EngineMessage.Tags
        switch key {
        case .media: (kind, tags) = (.media, .photoOrVideo)
        case .files: (kind, tags) = (.files, .file)
        case .links: (kind, tags) = (.links, .webPage)
        case .music: (kind, tags) = (.music, .music)
        case .voice: (kind, tags) = (.voice, .voiceOrInstantVideo)
        default: return
        }
        if let pane = paneContainerNode.profPane(key: key) as? PeerInfoVisualMediaPane {
            tags = pane.profShownTags
        }
        var threadId: Int64?
        if case let .replyThread(message) = sharedMediaChatLocation.chatLocation {
            threadId = message.threadId
        }
        ProfVse.run(context: context, peerId: sharedMediaChatLocation.peerId, threadId: threadId, kind: kind, tags: tags, forward: forward ? { [weak self] ids in
            self?.forwardMessages(messageIds: Set(ids))
        } : nil)
    }
}

func profVseTab(_ key: PeerInfoPaneKey) -> Bool {
    switch key {
    case .media, .files, .links, .music, .voice: return true
    default: return false
    }
}
