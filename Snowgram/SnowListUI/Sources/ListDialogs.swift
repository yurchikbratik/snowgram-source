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
import AccountContext
import PresentationDataUtils
import PromptUI
import SwiftSignalKit
import TelegramCore
import UndoUI
import SnowStrings

func dlgText(_ context: AccountContext, _ controller: ViewController?, title: String, value: String?, limit: Int = 1000, apply: @escaping (String?) -> Void) {
    controller?.present(promptController(context: context, text: title, value: value, characterLimit: limit, apply: apply), in: .window(.root))
}

func dlgYesNo(_ context: AccountContext, _ controller: ViewController?, title: String?, text: String, ok: String? = nil, destructive: Bool = false, apply: @escaping () -> Void) {
    let alert = textAlertController(context: context, title: title, text: text, actions: [
        TextAlertAction(type: .genericAction, title: L("sess.cancel"), action: {}),
        TextAlertAction(type: destructive ? .destructiveAction : .defaultAction, title: ok ?? context.sharedContext.currentPresentationData.with { $0 }.strings.Common_OK, action: apply)
    ])
    controller?.present(alert, in: .window(.root))
}

func dlgChoice(_ context: AccountContext, _ controller: ViewController?, title: String?, options: [(title: String, value: Int)], current: Int = -1, apply: @escaping (Int) -> Void) {
    let sheet = ActionSheetController(presentationData: context.sharedContext.currentPresentationData.with { $0 })
    var items: [ActionSheetItem] = []
    if let title { items.append(ActionSheetTextItem(title: title)) }
    for option in options {
        let mark = option.value == current ? "\u{2713} " : ""
        items.append(ActionSheetButtonItem(title: mark + option.title, color: .accent, action: { [weak sheet] in
            sheet?.dismissAnimated()
            apply(option.value)
        }))
    }
    sheet.setItemGroups([
        ActionSheetItemGroup(items: items),
        ActionSheetItemGroup(items: [ActionSheetButtonItem(title: L("sess.cancel"), color: .accent, font: .bold, action: { [weak sheet] in sheet?.dismissAnimated() })])
    ])
    controller?.present(sheet, in: .window(.root))
}

public func snowReadAll(context: AccountContext, controller: ViewController?) {
    dlgYesNo(context, controller, title: L("chat.markAll"), text: L("prz.markEvery"), ok: L("prz.read")) { [weak controller] in
        let _ = (context.engine.messages.markAllChatsAsReadInteractively(items: [(groupId: .root, filterPredicate: nil), (groupId: .archive, filterPredicate: nil)])
        |> deliverOnMainQueue).startStandalone(completed: {
            let pd = context.sharedContext.currentPresentationData.with { $0 }
            controller?.present(UndoOverlayController(presentationData: pd, content: .succeed(text: L("prz.allChats"), timeout: nil, customUndoText: nil), action: { _ in false }), in: .current)
        })
    }
}
