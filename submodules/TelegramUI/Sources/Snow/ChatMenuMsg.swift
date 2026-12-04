import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import UndoUI
import PresentationDataUtils
import ChatPresentationInterfaceState
import ChatControllerInteraction
import SnowChatUI
import SnowMenu
import SnowMenuUI
import SnowUdlUI
import SnowSettings
import SnowStrings

func snowCopyProtected(_ original: Bool, message: EngineRawMessage) -> Bool {
    if !original || SnowSettings.shared.zapCopy { return false }
    if SnowSettings.shared.zapGif && message.effectiveMedia.contains(where: { ($0 as? TelegramMediaFile)?.isAnimated == true }) {
        return false
    }
    return true
}

func snowSpoiler(_ message: EnqueueMessage, isFile: Bool) -> EnqueueMessage {
    guard SnowSettings.shared.photoSpoiler, !isFile, case let .message(_, attributes, _, media, _, _, _, _, _, _) = message, media?.media is TelegramMediaImage else { return message }
    if attributes.contains(where: { $0 is MediaSpoilerMessageAttribute }) { return message }
    return message.withUpdatedAttributes { $0 + [MediaSpoilerMessageAttribute()] }
}

func snowMessageMenuItems(context: AccountContext, state: ChatPresentationInterfaceState, message: EngineRawMessage, forwardMessages: [EngineRawMessage], canForward: Bool, isCopyProtected: Bool, isScheduled: Bool, controllerInteraction: ChatControllerInteraction, interfaceInteraction: ChatPanelInterfaceInteraction) -> (regular: [ContextMenuItem], destructive: [ContextMenuItem]) {
    let s = SnowSettings.shared
    var items: [ContextMenuItem] = []
    var destructive: [ContextMenuItem] = []
    let acc = context.account.peerId
    let out = !message.effectivelyIncoming(acc)
    let cloud = message.id.namespace == Namespaces.Message.Cloud && !isScheduled
    let chat: () -> ChatControllerImpl? = { [weak interfaceInteraction] in interfaceInteraction?.chatController() as? ChatControllerImpl }
    let undo: (String) -> Void = { [weak controllerInteraction] in controllerInteraction?.displayUndo(.succeed(text: $0, timeout: nil, customUndoText: nil)) }
    func icon(_ name: String, red: Bool = false) -> (PresentationTheme) -> UIImage? {
        return { theme in generateTintedImage(image: UIImage(bundleImageName: name), color: red ? theme.actionSheet.destructiveActionTextColor : theme.actionSheet.primaryTextColor) }
    }
    func add(_ title: String, _ iconName: String, _ action: @escaping () -> Void) {
        items.append(.action(ContextMenuActionItem(text: title, icon: icon(iconName), action: { _, f in
            f(.dismissWithoutContent)
            action()
        })))
    }

    let canHideNames = forwardMessages.contains(where: { m in !m.media.contains(where: { $0 is TelegramMediaDice || $0 is TelegramMediaWidget }) }) && (context.isPremium || !forwardMessages.contains(where: { $0.richText != nil }))
    if canForward && canHideNames && s.menuFwdNoName {
        let ids = forwardMessages.map { $0.id }.sorted()
        add(L("settings.forwardAnonymously"), "Chat/Context Menu/Forward") {
            guard let c = chat(), !ids.isEmpty, !c.presentAccountFrozenInfoIfNeeded(delay: true) else { return }
            c.commitPurposefulAction()
            c.forwardMessages(messageIds: ids, options: ChatInterfaceForwardOptionsState(hideNames: true, hideCaptions: false, unhideNamesOnCaptionChange: false), resetCurrent: false)
        }
    }

    if !message.udlVersions.isEmpty {
        let m = EngineMessage(message)
        add(L("udl.editHistory"), "Chat/Context Menu/Edit") {
            if let c = chat(), let screen = udlVersionsScreen(context: context, message: m) {
                c.push(screen)
            }
        }
    }

    if cloud, s.menuCopyId {
        let value = message.id.id
        items.append(.action(ContextMenuActionItem(text: L("settings.copyId"), icon: icon("Chat/Context Menu/Copy"), action: { [weak controllerInteraction] _, f in
            f(.default)
            UIPasteboard.general.string = "\(value)"
            controllerInteraction?.displayUndo(.copy(text: L("lok.idCopied")))
        })))
    }

    var isChannelPost = false
    if let channel = message.peers[message.id.peerId] as? TelegramChannel, case .broadcast = channel.info {
        isChannelPost = true
    }
    if cloud, s.menuSkrUser, !out, !isChannelPost, let author = message.author, author.id != acc, author.id != message.id.peerId || author is TelegramUser, !message.media.contains(where: { $0 is TelegramMediaAction }), let title = chatBanTitle(peer: EnginePeer(author)) {
        let authorId = author.id
        items.append(.action(ContextMenuActionItem(text: title, icon: icon("Chat/Context Menu/Restrict"), action: { _, f in
            f(.default)
            undo(chatBanToggle(peerId: authorId))
        })))
    }

    if cloud, s.menuSaveText, !message.text.isEmpty, !isCopyProtected {
        let text = message.text
        let id = message.id.id
        items.append(.action(ContextMenuActionItem(text: L("settings.saveTxt"), icon: icon("Chat/Context Menu/Save"), action: { _, f in
            f(.default)
            if let url = MenuExport.messageFile(text: text, id: id) {
                menuShare(context: context, url: url, view: chat()?.view)
            }
        })))
    }

    if cloud, s.menuSaveImg, !isCopyProtected || s.zapCopy, message.paidContent == nil, !message.containsSecretMedia {
        let summary = MenuExport.summary(EngineMessage(message))
        if !summary.isEmpty {
            let author = message.author.flatMap { EnginePeer($0).displayTitle(strings: state.strings, displayOrder: state.nameDisplayOrder) } ?? ""
            let entry = ExportEntry(author: author, date: Date(timeIntervalSince1970: Double(message.timestamp)), text: summary, out: out)
            let dark = state.theme.overallDarkAppearance
            items.append(.action(ContextMenuActionItem(text: L("settings.saveImage"), icon: icon("Chat/Context Menu/Save"), action: { _, f in
                f(.default)
                if let image = MenuExport.image(entry, dark: dark), let url = MenuExport.imageFile(image) {
                    menuShare(context: context, url: url, view: chat()?.view)
                }
            })))
        }
    }

    let sent = cloud && out && message.forwardInfo == nil && !message.flags.contains(.Failed) && !message.flags.isSending
    if sent, !message.attributes.contains(where: { $0 is AutoremoveTimeoutMessageAttribute }), message.media.contains(where: { ($0 as? TelegramMediaFile)?.isVoice == true }) {
        items.append(.action(ContextMenuActionItem(text: L("chat.reRecord"), icon: icon("Chat/Context Menu/Edit"), action: { _, f in
            f(.default)
            chat()?.snowVoiceReplaceStart(message)
        })))
    }

    if sent, state.sendPaidMessageStars == nil, !message.text.isEmpty, message.id.peerId.namespace != Namespaces.Peer.SecretChat, !message.media.contains(where: { !($0 is TelegramMediaWebpage) }) {
        let text = message.text
        let entities = message.textEntitiesAttribute?.entities ?? []
        let peerId = message.id.peerId
        let threadId = message.threadId
        items.append(.action(ContextMenuActionItem(text: L("chat.repeat"), icon: icon("Chat/Context Menu/Forward"), action: { _, f in
            f(.default)
            guard let c = chat() else { return }
            chatPovtorAsk(context: context, controller: c, peerId: peerId, threadId: threadId, text: text, entities: entities, toast: undo)
        })))
    }

    if cloud, !out, let author = message.author as? TelegramUser, author.id != acc, author.botInfo == nil, !message.media.contains(where: { $0 is TelegramMediaAction }) {
        let rights = chatAdminRights(state.renderedPeer?.peer.map { EnginePeer($0) })
        let chatId = message.id.peerId
        let userId = author.id
        let messageId = message.id
        if rights.ban {
            for ban in [false, true] {
                destructive.append(.action(ContextMenuActionItem(text: ban ? L("chat.banAuthor") : L("chat.kickAuthor"), textColor: .destructive, icon: icon("Chat/Context Menu/Restrict", red: true), action: { _, f in
                    f(.default)
                    guard let c = chat() else { return }
                    chatAdminAsk(context: context, controller: c, ban: ban, chat: chatId, user: userId, toast: undo)
                })))
            }
        }
        if rights.delete {
            destructive.append(.action(ContextMenuActionItem(text: L("chat.deleteEveryone"), textColor: .destructive, icon: icon("Chat/Context Menu/Delete", red: true), action: { _, f in
                f(.default)
                let _ = (context.engine.messages.deleteMessagesInteractively(messageIds: [messageId], type: .forEveryone) |> deliverOnMainQueue).startStandalone(completed: {
                    undo(L("zvonok.deleted"))
                })
            })))
        }
    }

    return (items, destructive)
}

extension ChatControllerImpl {
    func snowAlert(_ text: String) {
        present(textAlertController(context: context, title: nil, text: text, actions: [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]), in: .window(.root))
    }
}
