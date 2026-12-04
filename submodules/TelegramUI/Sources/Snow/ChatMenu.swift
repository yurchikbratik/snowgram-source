import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import UndoUI
import SnowChatUI
import SnowMenu
import SnowMenuUI
import SnowUdlUI
import SnowSettings
import SnowStrings

private struct Zamena {
    let acc: EnginePeer.Id
    let peer: EnginePeer.Id
    let target: EngineMessage.Id
    let replyTo: EngineMessage.Id?
    let since: Double
}

private var zamena: Zamena?

func snowVoiceReplace(context: AccountContext, peerId: EnginePeer.Id, messages: [EnqueueMessage]) -> (messages: [EnqueueMessage], replaced: Bool) {
    guard let z = zamena else { return (messages, false) }
    if CFAbsoluteTimeGetCurrent() - z.since > 600.0 {
        zamena = nil
        return (messages, false)
    }
    if z.acc != context.account.peerId || z.peer != peerId { return (messages, false) }
    zamena = nil
    let subject = z.replyTo.map { EngineMessageReplySubject(messageId: $0, quote: nil, innerSubject: nil) }
    let _ = context.engine.messages.deleteMessagesInteractively(messageIds: [z.target], type: .forEveryone).startStandalone()
    return (messages.map { $0.withUpdatedReplyToMessageId(subject) }, true)
}

extension ChatControllerImpl {
    func snowToast(_ text: String) {
        present(UndoOverlayController(presentationData: presentationData, content: .succeed(text: text, timeout: nil, customUndoText: nil), elevatedLayout: false, position: .bottom, animateInAsReplacement: false, action: { _ in true }), in: .current)
    }

    func snowChatMenuItems(peer: EnginePeer) -> [ContextMenuItem] {
        return snowChatActions(peer: peer).map { e in
            .action(ContextMenuActionItem(text: e.title, icon: { theme in
                generateTintedImage(image: UIImage(bundleImageName: e.icon), color: theme.actionSheet.primaryTextColor)
            }, action: { _, f in
                f(.default)
                e.action()
            }))
        }
    }

    func snowChatActions(peer: EnginePeer) -> [MenuAction] {
        let s = SnowSettings.shared
        let peerId = peer.id
        let isSelf = peerId == context.account.peerId
        let isSecret = peerId.namespace == Namespaces.Peer.SecretChat
        var items: [MenuAction] = []
        func item(_ title: String, _ icon: String, _ action: @escaping () -> Void) {
            items.append(MenuAction(title: title, icon: icon, action: action))
        }

        if s.cmNote {
            item(menuNoteTitle(context: context, peer: peerId), "Chat/Context Menu/Edit") { [weak self] in
                guard let self else { return }
                menuEditNote(context: self.context, peer: peerId, present: { [weak self] in self?.present($0, in: .window(.root)) }, changed: { [weak self] in
                    self?.requestLayout(transition: .animated(duration: 0.3, curve: .spring))
                })
            }
        }
        if s.cmFirst {
            item(L("settings.jumpFirst"), "Chat/Context Menu/Search") { [weak self] in
                self?.scrollToStartOfHistory()
            }
        }
        if s.cmDeleted {
            item(L("settings.deletedMessages"), "Chat/Context Menu/Delete") { [weak self] in
                guard let self else { return }
                self.push(udlLogScreen(context: self.context, peer: peerId))
            }
        }
        if s.cmRestore && !isSelf && !isSecret && udlHasArhiv(context: context, peer: peerId) {
            item(L("chat.copyCleared"), "Chat/Context Menu/Message") { [weak self] in
                guard let self else { return }
                self.push(udlArhivScreen(context: self.context, peer: peerId))
            }
        }
        if s.cmHide && !isSelf && !isSecret, let title = chatBanTitle(peer: peer) {
            item(title, "Chat/Context Menu/Restrict") { [weak self] in
                self?.snowToast(chatBanToggle(peerId: peerId))
            }
        }
        if s.cmLock {
            let z = snowZamokItem(peerId: peerId)
            item(z.title, z.icon, z.action)
        }
        if !isSelf {
            let h = snowSkrItem(peerId: peerId)
            item(h.title, h.icon, h.action)
        }
        if !isSecret && !peer._asPeer().isCopyProtectionEnabled(for: .copy) {
            item(L("chat.exportChat"), "Chat/Context Menu/Save") { [weak self] in
                self?.snowExportChat()
            }
        }
        if s.cmClearMine && !isSelf && !isSecret {
            item(L("settings.deleteAll"), "Chat/Context Menu/Clear") { [weak self] in
                guard let self else { return }
                chatUdalitMoiAsk(context: self.context, controller: self, peerId: peerId, toast: { [weak self] in self?.snowToast($0) })
            }
        }
        if s.cmAutoDel && !isSelf && !isSecret {
            item(avtoudlTitle(acc: context.account.peerId.toInt64(), peer: peerId.toInt64()), "Chat/Context Menu/Clear") { [weak self] in
                guard let self else { return }
                avtoudlChoose(context: self.context, controller: self, peerId: peerId)
            }
        }
        return items
    }

    func snowExportChat() {
        guard let peerId = chatLocation.peerId else { return }
        snowToast(L("chat.preparingExport"))
        let acc = context.account.peerId
        let strings = presentationData.strings
        let order = presentationData.nameDisplayOrder
        let signal = menuExportMessages(account: context.account, peerId: peerId)
        |> map { peer, messages -> (String, [ExportEntry]) in
            var names: [EnginePeer.Id: String] = [:]
            var entries: [ExportEntry] = []
            for m in messages {
                let text = MenuExport.summary(m)
                if text.isEmpty { continue }
                var author = ""
                if let a = m.author {
                    if let n = names[a.id] {
                        author = n
                    } else {
                        author = a.displayTitle(strings: strings, displayOrder: order)
                        names[a.id] = author
                    }
                }
                entries.append(ExportEntry(author: author, date: Date(timeIntervalSince1970: Double(m.timestamp)), text: text, out: !m.effectivelyIncoming(acc)))
            }
            return (peer?.displayTitle(strings: strings, displayOrder: order) ?? "", entries)
        }
        let _ = (signal |> deliverOnMainQueue).startStandalone(next: { [weak self] title, entries in
            guard let self else { return }
            if entries.isEmpty {
                self.snowToast(L("chat.noSaved"))
                return
            }
            guard let url = MenuExport.chatFile(title: title, entries: entries) else {
                self.snowToast(L("lok.couldNot"))
                return
            }
            menuShare(context: self.context, url: url, view: self.view)
        })
    }

    func snowVoiceReplaceStart(_ message: EngineRawMessage) {
        let replyTo = message.attributes.compactMap { $0 as? ReplyMessageAttribute }.first?.messageId
        zamena = Zamena(acc: context.account.peerId, peer: message.id.peerId, target: message.id, replyTo: replyTo, since: CFAbsoluteTimeGetCurrent())
        snowToast(L("chat.recordNew"))
    }

    func snowVoiceReplaceMessages(_ messages: [EnqueueMessage], peerId: EnginePeer.Id) -> [EnqueueMessage] {
        let r = snowVoiceReplace(context: context, peerId: peerId, messages: messages)
        if r.replaced { snowToast(L("chat.voiceMessage")) }
        return r.messages
    }
}
