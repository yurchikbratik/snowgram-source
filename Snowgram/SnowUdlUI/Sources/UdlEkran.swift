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
import ItemListUI
import PresentationDataUtils
import AccountContext
import AlertUI
import SnowSettings
import SnowStrings
import SnowUdl

private struct UdlNote: ItemListNodeEntry {
    let index: Int32
    let text: String

    var stableId: Int32 { index }
    var section: ItemListSectionId { 0 }

    static func <(lhs: UdlNote, rhs: UdlNote) -> Bool {
        lhs.index < rhs.index
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: 0)
    }
}

private func udlNotes(context: AccountContext, title: String, notes: [String]) -> ViewController {
    let signal = context.sharedContext.presentationData
    |> map { pd -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let state = ItemListControllerState(presentationData: ItemListPresentationData(pd), title: .text(title), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: pd.strings.Common_Back))
        let list = ItemListNodeState(presentationData: ItemListPresentationData(pd), entries: notes.enumerated().map { UdlNote(index: Int32($0.offset), text: $0.element) }, style: .blocks, animateChanges: false)
        return (state, (list, ()))
    }
    return ItemListController(context: context, state: signal)
}

private func udlConfirm(context: AccountContext, screen: ViewController, title: String, text: String, apply: @escaping () -> Void) {
    let pd = context.sharedContext.currentPresentationData.with { $0 }
    let alert = textAlertController(context: context, title: title, text: text, actions: [
        TextAlertAction(type: .genericAction, title: pd.strings.Common_Cancel, action: {}),
        TextAlertAction(type: .destructiveAction, title: pd.strings.Common_OK, action: apply)
    ])
    screen.present(alert, in: .window(.root))
}

public func udlLogScreen(context: AccountContext, peer: EnginePeer.Id?) -> ViewController {
    let acc = context.account.peerId.toInt64()
    let peerValue = peer?.toInt64()
    let logged = UdlLog.entries(acc: acc, peer: peerValue)
    if logged.isEmpty {
        var notes: [String] = []
        if !SnowSettings.shared.udlLog {
            notes.append(L("udl.deletionLog"))
        }
        notes.append(L("udl.nothingDeleted"))
        return udlNotes(context: context, title: L("settings.deletedMessages"), notes: notes)
    }
    let shown = Array(logged.prefix(300).reversed())
    let title = logged.count > shown.count ? L("udl.last", shown.count, logged.count) : L("settings.deletedMessages")
    return UdlChat(context: context, title: title, messages: udlLogMessages(engine: context.engine, accountPeerId: context.account.peerId, entries: shown), actionTitle: L("chat.clear"), action: { screen in
        udlConfirm(context: context, screen: screen, title: L("udl.clearLog"), text: L("udl.entriesRemoved"), apply: { [weak screen] in
            UdlLog.clear(acc: acc, peer: peerValue)
            screen?.dismiss()
        })
    })
}

public func udlArhivScreen(context: AccountContext, peer: EnginePeer.Id) -> ViewController {
    let acc = context.account.peerId.toInt64()
    let peerValue = peer.toInt64()
    guard let chat = UdlArhiv.chat(acc: acc, peer: peerValue), !chat.messages.isEmpty else {
        return udlNotes(context: context, title: L("udl.chatCopy"), notes: [L("udl.thereNo")])
    }
    return UdlChat(context: context, title: L("udl.chatCopy"), messages: udlArhivMessages(engine: context.engine, accountPeerId: context.account.peerId, chat: chat), actionTitle: L("zvonok.delete"), action: { screen in
        udlConfirm(context: context, screen: screen, title: L("udl.deleteCopy"), text: L("udl.copyRemoved"), apply: { [weak screen] in
            UdlArhiv.remove(acc: acc, peer: peerValue)
            screen?.dismiss()
        })
    })
}

public func udlHasArhiv(context: AccountContext, peer: EnginePeer.Id) -> Bool {
    UdlArhiv.chat(acc: context.account.peerId.toInt64(), peer: peer.toInt64()) != nil
}

public func udlVersionsScreen(context: AccountContext, message: EngineMessage) -> ViewController? {
    guard let list = udlVersionMessages(message) else { return nil }
    return UdlChat(context: context, title: L("udl.editHistory"), messages: .single(list), actionTitle: nil, action: nil)
}
