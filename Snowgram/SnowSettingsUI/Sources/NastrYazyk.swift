import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils
import AccountContext
import TranslateUI
import SnowStrings

private let yazyki: [(code: String, name: String, en: String)] = [
    ("en", "English", "English"), ("ru", "Русский", "Russian"), ("uk", "Українська", "Ukrainian"),
    ("be", "Беларуская", "Belarusian"), ("kk", "Қазақша", "Kazakh"), ("uz", "O'zbekcha", "Uzbek"),
    ("az", "Azərbaycanca", "Azerbaijani"), ("hy", "Հայերեն", "Armenian"), ("ka", "ქართული", "Georgian"),
    ("ky", "Кыргызча", "Kyrgyz"), ("tg", "Тоҷикӣ", "Tajik"), ("tk", "Türkmençe", "Turkmen"),
    ("ro", "Română", "Romanian"), ("de", "Deutsch", "German"), ("es", "Español", "Spanish"),
    ("fr", "Français", "French"), ("it", "Italiano", "Italian"), ("pt", "Português", "Portuguese"),
    ("pl", "Polski", "Polish"), ("tr", "Türkçe", "Turkish"), ("ar", "العربية", "Arabic"),
    ("fa", "فارسی", "Persian"), ("he", "עברית", "Hebrew"), ("zh", "中文", "Chinese"),
    ("ja", "日本語", "Japanese")
]

func yazykLabel() -> String {
    let m = SnowLang.mode
    if m != "auto", let y = yazyki.first(where: { $0.code == m }) { return y.name }
    return L("settings.sameApp")
}

private struct YazykEntry: ItemListNodeEntry {
    enum Kind: Equatable {
        case search, auto, lang, empty
    }

    let order: Int32
    let kind: Kind
    let code: String
    let title: String
    let subtitle: String
    let checked: Bool

    var stableId: Int32 { order }
    var section: ItemListSectionId { kind == .search ? 0 : 1 }

    static func <(lhs: YazykEntry, rhs: YazykEntry) -> Bool {
        lhs.order < rhs.order
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let args = arguments as! YazykArgs
        switch kind {
        case .search:
            return ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(), text: subtitle, placeholder: title, type: .regular(capitalization: false, autocorrection: false), returnKeyType: .search, clearType: .always, tag: YazykTag(), sectionId: section, textUpdated: { v in
                args.search(v)
            }, action: {})
        case .empty:
            return ItemListTextItem(presentationData: presentationData, text: .plain(title), sectionId: section)
        case .auto, .lang:
            let code = self.code
            return LocalizationListItem(presentationData: presentationData, systemStyle: .glass, id: code, title: title, subtitle: subtitle, checked: checked, activity: false, loading: false, editing: LocalizationListItemEditing(editable: false, editing: false, revealed: false, reorderable: false), sectionId: section, alwaysPlain: false, action: {
                args.select(code)
            }, setItemWithRevealedOptions: nil, removeItem: nil)
        }
    }
}

private final class YazykTag: ItemListItemTag {
    func isEqual(to other: ItemListItemTag) -> Bool {
        other is YazykTag
    }
}

private final class YazykArgs {
    let select: (String) -> Void
    let search: (String) -> Void

    init(select: @escaping (String) -> Void, search: @escaping (String) -> Void) {
        self.select = select
        self.search = search
    }
}

private func fold(_ t: String) -> String {
    t.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
}

private func yazykEntries(_ query: String) -> [YazykEntry] {
    let mode = SnowLang.mode
    let autoCode = SnowLang.supported(SnowLang.auto)
    let autoName = yazyki.first(where: { $0.code == autoCode })?.name ?? "English"
    var res = [YazykEntry(order: 0, kind: .search, code: "", title: L("settings.search"), subtitle: query, checked: false)]
    let q = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
    let fits: ([String]) -> Bool = { texts in q.isEmpty || texts.contains { fold($0).contains(q) } }

    let autoTitle = L("settings.sameApp")
    if fits([autoTitle, "Same as the app", "Как в приложении", "auto", autoName]) {
        res.append(YazykEntry(order: 1, kind: .auto, code: "auto", title: autoTitle, subtitle: autoName, checked: mode == "auto"))
    }
    for (i, y) in yazyki.enumerated() where fits([y.name, y.en, y.code]) {
        res.append(YazykEntry(order: Int32(i + 2), kind: .lang, code: y.code, title: y.name, subtitle: y.en, checked: mode == y.code))
    }
    if res.count == 1 {
        res.append(YazykEntry(order: 1000, kind: .empty, code: "", title: L("znak.nothingFound"), subtitle: "", checked: false))
    }
    return res
}

func yazykScreen(context: AccountContext) -> ViewController {
    let refresh = ValuePromise<Int>(0, ignoreRepeated: false)
    var counter = 0
    var query = ""
    weak var screen: ViewController?
    let bump = {
        counter += 1
        refresh.set(counter)
    }

    let args = YazykArgs(select: { code in
        if code == SnowLang.mode { return }
        let before = SnowLang.code
        SnowLang.mode = code
        bump()
        if SnowLang.code != before {
            Queue.mainQueue().async {
                NastrAct(context: context, controller: screen, refresh: {}).offerRestart()
            }
        }
    }, search: { t in
        if query != t {
            query = t
            bump()
        }
    })

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, refresh.get())
    |> map { pd, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let cs = ItemListControllerState(presentationData: ItemListPresentationData(pd), title: .text(L("skr.language")), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: pd.strings.Common_Back))
        let ls = ItemListNodeState(presentationData: ItemListPresentationData(pd), entries: yazykEntries(query), style: .blocks, ensureVisibleItemTag: query.isEmpty ? nil : YazykTag(), animateChanges: false)
        return (cs, (ls, args))
    }

    let c = ItemListController(context: context, state: signal)
    screen = c
    return c
}
