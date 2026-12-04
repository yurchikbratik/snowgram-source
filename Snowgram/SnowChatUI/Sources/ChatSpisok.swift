import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils
import AccountContext
import PromptUI
import SnowStrings

final class ChatAct {
    let context: AccountContext
    weak var controller: ViewController?

    init(context: AccountContext, controller: ViewController?) {
        self.context = context
        self.controller = controller
    }

    var pd: PresentationData { context.sharedContext.currentPresentationData.with { $0 } }

    func present(_ c: ViewController) {
        controller?.present(c, in: .window(.root))
    }

    func message(_ text: String) {
        present(textAlertController(context: context, title: nil, text: text, actions: [TextAlertAction(type: .defaultAction, title: pd.strings.Common_OK, action: {})]))
    }

    func confirm(_ text: String, title: String? = nil, ok: String, destructive: Bool = true, apply: @escaping () -> Void) {
        present(textAlertController(context: context, title: title, text: text, actions: [
            TextAlertAction(type: .genericAction, title: L("sess.cancel"), action: {}),
            TextAlertAction(type: destructive ? .destructiveAction : .defaultAction, title: ok, action: apply)
        ]))
    }

    func choice(_ title: String, _ options: [(title: String, value: Int)], current: Int, apply: @escaping (Int) -> Void) {
        let sheet = ActionSheetController(presentationData: pd)
        var items: [ActionSheetItem] = [ActionSheetTextItem(title: title)]
        for o in options {
            items.append(ActionSheetButtonItem(title: (o.value == current ? "\u{2713} " : "") + o.title, color: .accent, action: { [weak sheet] in
                sheet?.dismissAnimated()
                apply(o.value)
            }))
        }
        sheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            ActionSheetItemGroup(items: [ActionSheetButtonItem(title: L("sess.cancel"), color: .accent, font: .bold, action: { [weak sheet] in
                sheet?.dismissAnimated()
            })])
        ])
        present(sheet)
    }
}

private struct Entry: ItemListNodeEntry {
    enum Kind {
        case add, row, clear, footer
    }

    let index: Int32
    let sectionId: Int32
    let kind: Kind
    let title: String
    var detail = ""
    var stored = ""

    var stableId: String {
        switch kind {
        case .add: return "add"
        case .row: return "row:" + stored
        case .clear: return "clear"
        case .footer: return "footer"
        }
    }

    var section: ItemListSectionId { sectionId }

    static func <(lhs: Entry, rhs: Entry) -> Bool {
        lhs.index < rhs.index
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let a = arguments as! Args
        let stored = self.stored
        switch kind {
        case .add:
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .natural, sectionId: section, style: .blocks, action: { a.add() })
        case .row:
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: detail, sectionId: section, style: .blocks, action: { a.tap(stored) }, titleMultiline: true)
        case .clear:
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .destructive, alignment: .natural, sectionId: section, style: .blocks, action: { a.clear() })
        case .footer:
            return ItemListTextItem(presentationData: presentationData, text: .plain(title), sectionId: section)
        }
    }
}

private final class Args {
    let add: () -> Void
    let tap: (String) -> Void
    let clear: () -> Void

    init(add: @escaping () -> Void, tap: @escaping (String) -> Void, clear: @escaping () -> Void) {
        self.add = add
        self.tap = tap
        self.clear = clear
    }
}

func chatSpisok(
    context: AccountContext,
    title: String,
    addTitle: String,
    footer: String,
    prompt: String,
    placeholder: String,
    items: @escaping () -> [String],
    display: @escaping (String) -> (String, String),
    add: @escaping (String, @escaping (String?) -> Void) -> Void,
    remove: @escaping (String) -> Void,
    clear: @escaping () -> Void,
    observe: ((@escaping () -> Void) -> Void)? = nil
) -> ViewController {
    let refresh = ValuePromise<Int>(0, ignoreRepeated: false)
    var counter = 0
    let bump: () -> Void = {
        Queue.mainQueue().async {
            counter += 1
            refresh.set(counter)
        }
    }
    let act = ChatAct(context: context, controller: nil)
    let args = Args(add: {
        act.present(promptController(context: context, text: prompt, value: nil, placeholder: placeholder, characterLimit: 300, apply: { value in
            guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return }
            add(value) { error in
                if let error { act.message(error) }
                bump()
            }
        }))
    }, tap: { stored in
        act.confirm(L("chat.removeEntry"), ok: L("chat.remove")) {
            remove(stored)
            bump()
        }
    }, clear: {
        act.confirm(L("chat.clearWhole"), ok: L("chat.clear")) {
            clear()
            bump()
        }
    })

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, refresh.get())
    |> map { pd, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        var entries: [Entry] = [Entry(index: 0, sectionId: 0, kind: .add, title: addTitle)]
        var index: Int32 = 1
        var shown = Set<String>()
        let lines = items()
        for line in lines where shown.insert(line).inserted {
            let d = display(line)
            entries.append(Entry(index: index, sectionId: 1, kind: .row, title: d.0, detail: d.1, stored: line))
            index += 1
        }
        if !lines.isEmpty {
            entries.append(Entry(index: index, sectionId: 2, kind: .clear, title: L("chat.clearList")))
            index += 1
        }
        entries.append(Entry(index: index, sectionId: 3, kind: .footer, title: footer))
        let state = ItemListControllerState(presentationData: ItemListPresentationData(pd), title: .text(title), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: pd.strings.Common_Back))
        let list = ItemListNodeState(presentationData: ItemListPresentationData(pd), entries: entries, style: .blocks, animateChanges: false)
        return (state, (list, args))
    }
    let controller = ItemListController(context: context, state: signal)
    act.controller = controller
    observe?(bump)
    return controller
}
