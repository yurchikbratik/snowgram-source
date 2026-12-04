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
import TelegramCore
import AccountContext
import PresentationDataUtils
import PromptUI
import SnowSettings
import SnowStrings
import SnowMenu

public func menuBotButton(context: AccountContext, button: ReplyMarkupButton, present: (ViewController) -> Void) -> Bool {
    guard SnowSettings.shared.botInspect, let info = MenuBot.describe(button) else { return false }
    present(textAlertController(context: context, title: L("obsh.buttonData"), text: info.text, actions: [
        TextAlertAction(type: .defaultAction, title: L("obsh.copy"), action: {
            UIPasteboard.general.string = info.copy
        }),
        TextAlertAction(type: .genericAction, title: L("zvonok.close"), action: {})
    ]))
    return true
}

public func menuEditNote(context: AccountContext, peer: EnginePeer.Id, present: (ViewController) -> Void, changed: @escaping () -> Void) {
    let acc = context.account.peerId.toInt64()
    let p = peer.toInt64()
    present(promptController(context: context, text: L("settings.chatNote"), value: MenuNotes.note(acc: acc, peer: p), placeholder: L("chat.privateNote"), characterLimit: MenuNotes.maxLength, apply: { value in
        guard let value else { return }
        MenuNotes.set(acc: acc, peer: p, note: value)
        changed()
    }))
}

public func menuNoteTitle(context: AccountContext, peer: EnginePeer.Id) -> String {
    let preview = MenuNotes.preview(acc: context.account.peerId.toInt64(), peer: peer.toInt64())
    return preview.isEmpty ? L("settings.chatNote") : L("chat.note") + " " + preview
}

public func menuShare(context: AccountContext, url: URL, view: UIView?) {
    let c = UIActivityViewController(activityItems: [url], applicationActivities: nil)
    if let popover = c.popoverPresentationController, let view {
        popover.sourceView = view
        popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1.0, height: 1.0)
    }
    context.sharedContext.applicationBindings.presentNativeController(c)
}
