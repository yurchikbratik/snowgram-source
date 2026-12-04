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
import PromptUI
import UndoUI
import TextFormat
import SnowSettings
import SnowStrings
import SnowConfig
import SnowTools

final class NastrAct {
    let context: AccountContext
    weak var controller: ViewController?
    let refresh: () -> Void

    init(context: AccountContext, controller: ViewController?, refresh: @escaping () -> Void) {
        self.context = context
        self.controller = controller
        self.refresh = refresh
    }

    var pd: PresentationData { context.sharedContext.currentPresentationData.with { $0 } }

    var host: ToolsHost {
        ToolsHost(shared: context.sharedContext, present: { self.present($0) }, refresh: refresh)
    }

    func present(_ c: ViewController) {
        controller?.present(c, in: .window(.root))
    }

    func push(_ c: ViewController) {
        controller?.push(c)
    }

    func message(_ text: String, title: String? = nil) {
        present(textAlertController(context: context, title: title, text: text, actions: [TextAlertAction(type: .defaultAction, title: pd.strings.Common_OK, action: {})]))
    }

    func confirm(_ title: String?, _ text: String, ok: String, destructive: Bool = true, apply: @escaping () -> Void) {
        present(textAlertController(context: context, title: title, text: text, actions: [
            TextAlertAction(type: .genericAction, title: L("sess.cancel"), action: {}),
            TextAlertAction(type: destructive ? .destructiveAction : .defaultAction, title: ok, action: apply)
        ]))
    }

    func choice(_ title: String?, _ options: [(title: String, value: Int)], current: Int, apply: @escaping (Int) -> Void) {
        let sheet = ActionSheetController(presentationData: pd)
        var items: [ActionSheetItem] = []
        if let title {
            items.append(ActionSheetTextItem(title: title))
        }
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

    func text(_ title: String, value: String?, placeholder: String? = nil, limit: Int = 1000, hint: String? = nil, apply: @escaping (String?) -> Void) {
        present(promptController(context: context, text: title, subtitle: hint, value: value, placeholder: placeholder, characterLimit: limit, apply: apply))
    }

    func offerRestart() {
        let c = UndoOverlayController(presentationData: pd, content: .info(title: L("vhod.restartNeeded"), text: L("vhod.changeApplies"), timeout: 8.0, customUndoText: L("vhod.restartNow")), elevatedLayout: false, position: .top, action: { v in
            if case .undo = v { toolsRestart() }
            return true
        })
        controller?.present(c, in: .current)
    }
}

private let footerEmoji: Int64 = 5449449325434266744

struct NastrEntry: ItemListNodeEntry {
    enum Kind: Int32 {
        case header, toggle, disclosure, section, search, info, slider, footer
    }

    let order: Int32
    let sectionId: Int32
    let kind: Kind
    let key: String
    let title: String
    var label = ""
    var value = false
    var number = 0
    var stable: Int32?

    var stableId: Int32 {
        stable ?? order * 8 + kind.rawValue
    }

    var section: ItemListSectionId { sectionId }

    static func <(lhs: NastrEntry, rhs: NastrEntry) -> Bool {
        lhs.order < rhs.order
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let args = arguments as! NastrArgs
        let key = self.key
        switch kind {
        case .header:
            return ItemListSectionHeaderItem(presentationData: presentationData, text: title, sectionId: section)
        case .toggle:
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, maximumNumberOfLines: 0, sectionId: section, style: .blocks, updated: { v in
                args.toggle(key, v)
            })
        case .search:
            let item = ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(), text: label, placeholder: title, type: .regular(capitalization: false, autocorrection: false), returnKeyType: .search, clearType: .always, tag: NastrSearchTag(), sectionId: section, textUpdated: { v in
                args.search(v)
            }, action: {})
            item.snowPlaceholderCycle = ["settings.deletedMessages", "settings.ghostMode", "chat.hiddenChats", "settings.profileColour", "settings.alwaysOnline", "settings.chatNote", "settings.averageReply"].map { L($0) }
            return item
        case .info:
            return ItemListTextItem(presentationData: presentationData, text: .plain(title), sectionId: section)
        case .footer:
            return NastrPodpisItem(context: args.context, theme: presentationData.theme, text: podpis(args.context, presentationData), sectionId: section, openUrl: { args.openUrl($0) })
        case .slider:
            let row = args.stan.rows[key]
            let p = row?.polzunok
            return NastrPolzunokItem(theme: presentationData.theme, title: title, value: number, minValue: p?.min ?? 0, maxValue: p?.max ?? 100, step: p?.step ?? 5, suffix: p?.suffix ?? "%", valueLabels: p?.labels ?? [:], valueText: label.isEmpty ? nil : label, sectionId: section, updated: { v in
                row?.slide(v)
            })
        case .disclosure, .section:
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: section, style: .blocks, action: {
                args.tap(key)
            }, titleMultiline: true)
        }
    }
}

private func podpis(_ context: AccountContext, _ pd: ItemListPresentationData) -> NSAttributedString {
    let font = Font.regular(pd.fontSize.itemListBaseHeaderFontSize)
    let color = pd.theme.list.freeTextColor
    let text = NSMutableAttributedString()
    text.append(NSAttributedString(string: "❄️", attributes: [
        .font: font,
        .foregroundColor: color,
        ChatTextInputAttributes.customEmoji: ChatTextInputTextCustomEmojiAttribute(interactivelySelectedFromPackId: nil, fileId: footerEmoji, file: nil)
    ]))
    let dev = SnowConfig.developerUsername
    if !dev.isEmpty {
        text.append(NSAttributedString(string: " made by ", font: font, textColor: color))
        text.append(NSAttributedString(string: "@" + dev, attributes: [
            .font: font,
            .foregroundColor: pd.theme.list.itemAccentColor,
            NSAttributedString.Key(rawValue: TelegramTextAttributes.URL): SnowConfig.developerUrl.isEmpty ? "https://t.me/" + dev : SnowConfig.developerUrl
        ]))
    }
    return text
}

final class NastrSearchTag: ItemListItemTag {
    func isEqual(to other: ItemListItemTag) -> Bool {
        other is NastrSearchTag
    }
}

final class NastrStan {
    var rows: [String: NastrRow] = [:]
    var query = ""
}

final class NastrArgs {
    let context: AccountContext
    let stan: NastrStan
    let toggle: (String, Bool) -> Void
    let tap: (String) -> Void
    let search: (String) -> Void
    let openUrl: (String) -> Void

    init(context: AccountContext, stan: NastrStan, toggle: @escaping (String, Bool) -> Void, tap: @escaping (String) -> Void, search: @escaping (String) -> Void, openUrl: @escaping (String) -> Void) {
        self.context = context
        self.stan = stan
        self.toggle = toggle
        self.tap = tap
        self.search = search
        self.openUrl = openUrl
    }
}

private final class Weak {
    weak var value: ViewController?
}

private func entry(_ r: NastrRow, order: Int32, section: Int32, stable: Int32? = nil) -> NastrEntry {
    switch r.kind {
    case .toggle:
        return NastrEntry(order: order, sectionId: section, kind: .toggle, key: r.id, title: r.title, value: r.get(), stable: stable)
    case .slider:
        return NastrEntry(order: order, sectionId: section, kind: .slider, key: r.id, title: r.title, label: r.numberText, number: r.number, stable: stable)
    default:
        return NastrEntry(order: order, sectionId: section, kind: .disclosure, key: r.id, title: r.title, label: r.value(), stable: stable)
    }
}

private func razdelEntries(_ rz: NastrRazdel, _ stan: NastrStan) -> [NastrEntry] {
    var res: [NastrEntry] = []
    var order: Int32 = 0
    var group: Int32 = 0
    for r in rz.rows {
        if r.kind == .sub {
            group += 1
            order += 1
            res.append(NastrEntry(order: order, sectionId: group, kind: .header, key: "", title: r.title))
            continue
        }
        if !r.when() { continue }
        stan.rows[r.id] = r
        order += 1
        res.append(entry(r, order: order, section: group))
    }
    return res.enumerated().filter { i, e in
        !(e.kind == .header && (i + 1 >= res.count || res[i + 1].kind == .header))
    }.map { $0.element }
}

private func norm(_ t: String) -> String {
    t.lowercased().replacingOccurrences(of: "ё", with: "е").replacingOccurrences(of: "«", with: "").replacingOccurrences(of: "»", with: "")
}

private func rank(_ words: [String], _ whole: String, _ title: String) -> Int? {
    let t = norm(title)
    for w in words where !t.contains(w) { return nil }
    if t.hasPrefix(whole) { return 0 }
    if t.contains(" " + whole) { return 1 }
    return 2
}

private func stableId(_ key: String) -> Int32 {
    var h: UInt32 = 2166136261
    for b in key.utf8 { h = (h ^ UInt32(b)) &* 16777619 }
    return Int32(bitPattern: (h % 1_000_000_000) + 10_000)
}

private let linksKey = "snowLinks"
private let langKey = "language"

private func searchEntries(_ query: String, _ stan: NastrStan) -> [NastrEntry] {
    let whole = norm(query)
    let words = whole.split(separator: " ").map(String.init)
    if words.isEmpty { return [] }
    var found: [(rank: Int, entry: NastrEntry)] = []
    var rows: [(rank: Int, entry: NastrEntry)] = []
    var seen = Set<String>()
    for rz in nastrRazdely() {
        if let k = rank(words, whole, rz.title) {
            let key = "section:" + rz.id
            found.append((k, NastrEntry(order: 0, sectionId: 1, kind: .section, key: key, title: rz.title, stable: stableId(key))))
        }
        for r in rz.rows where r.kind != .sub && !seen.contains(r.id) && r.when() {
            guard let k = rank(words, whole, r.title) else { continue }
            seen.insert(r.id)
            stan.rows[r.id] = r
            rows.append((k, entry(r, order: 0, section: 2, stable: stableId(r.id))))
        }
    }
    let fixed: [(key: String, title: String, label: String)] = [(langKey, L("skr.language"), yazykLabel()), (linksKey, L("settings.aboutSnowgram"), "")]
    for f in fixed {
        guard let k = rank(words, whole, f.title) else { continue }
        rows.append((k, NastrEntry(order: 0, sectionId: 2, kind: .disclosure, key: f.key, title: f.title, label: f.label, stable: stableId(f.key))))
    }
    let sorted = found.enumerated().sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }.map { $0.element.entry }
        + rows.enumerated().sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }.map { $0.element.entry }
    var res: [NastrEntry] = []
    var order: Int32 = 1000
    for e in sorted {
        order += 1
        res.append(NastrEntry(order: order, sectionId: e.sectionId, kind: e.kind, key: e.key, title: e.title, label: e.label, value: e.value, number: e.number, stable: e.stable))
    }
    if res.isEmpty {
        res.append(NastrEntry(order: 1001, sectionId: 1, kind: .info, key: "", title: L("znak.nothingFound"), stable: 9_999))
    }
    return res
}

private func mainEntries(_ stan: NastrStan) -> [NastrEntry] {
    var res = [NastrEntry(order: 1, sectionId: 0, kind: .search, key: "", title: L("settings.searchFeatures"), label: stan.query)]
    let q = stan.query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if !q.isEmpty {
        return res + searchEntries(q, stan)
    }
    var order: Int32 = 2
    res.append(NastrEntry(order: order, sectionId: 1, kind: .disclosure, key: langKey, title: L("skr.language"), label: yazykLabel()))
    for rz in nastrRazdely() {
        order += 1
        res.append(NastrEntry(order: order, sectionId: 2, kind: .section, key: "section:" + rz.id, title: rz.title))
    }
    order += 1
    res.append(NastrEntry(order: order, sectionId: 3, kind: .disclosure, key: linksKey, title: L("settings.aboutSnowgram")))
    order += 1
    res.append(NastrEntry(order: order, sectionId: 3, kind: .footer, key: "", title: ""))
    return res
}

private func listScreen(context: AccountContext, title: @escaping () -> String, entries: @escaping (NastrStan) -> [NastrEntry], tap: @escaping (NastrAct, String) -> Void) -> ViewController {
    let refresh = ValuePromise<Int>(0, ignoreRepeated: false)
    let holder = Weak()
    let stan = NastrStan()
    var counter = 0
    let bump = {
        Queue.mainQueue().async {
            counter += 1
            refresh.set(counter)
        }
    }
    let observer = SnowSettings.shared.observe { _ in bump() }
    let act = { NastrAct(context: context, controller: holder.value, refresh: bump) }

    let args = NastrArgs(context: context, stan: stan, toggle: { key, v in
        guard let r = stan.rows[key] else { return }
        r.set(v)
        bump()
        if r.restart {
            Queue.mainQueue().async { act().offerRestart() }
        }
    }, tap: { key in
        if let r = stan.rows[key], r.kind == .action {
            r.tap(act())
        } else {
            tap(act(), key)
        }
    }, search: { t in
        if stan.query != t {
            stan.query = t
            bump()
        }
    }, openUrl: { url in
        let pd = context.sharedContext.currentPresentationData.with { $0 }
        context.sharedContext.openExternalUrl(context: context, urlContext: .generic, url: url, forceExternal: false, presentationData: pd, navigationController: holder.value?.navigationController as? NavigationController, dismissInput: {})
    })

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, refresh.get())
    |> map { pd, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let cs = ItemListControllerState(presentationData: ItemListPresentationData(pd), title: .text(title()), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: pd.strings.Common_Back))
        let ls = ItemListNodeState(presentationData: ItemListPresentationData(pd), entries: entries(stan), style: .blocks, ensureVisibleItemTag: stan.query.isEmpty ? nil : NastrSearchTag(), animateChanges: false)
        return (cs, (ls, args))
    }
    |> afterDisposed {
        SnowSettings.shared.stopObserving(observer)
    }

    let c = ItemListController(context: context, state: signal)
    holder.value = c
    return c
}

public func nastrScreen(context: AccountContext) -> ViewController {
    return listScreen(context: context, title: { "Snowgram" }, entries: mainEntries, tap: { a, key in
        if key.hasPrefix("section:") {
            a.push(razdelScreen(context: a.context, id: String(key.dropFirst("section:".count))))
            return
        }
        switch key {
        case langKey:
            a.push(yazykScreen(context: a.context))
        case linksKey:
            ssylki(a)
        default:
            break
        }
    })
}

private func razdelScreen(context: AccountContext, id: String) -> ViewController {
    return listScreen(context: context, title: {
        nastrRazdely().first(where: { $0.id == id })?.title ?? "Snowgram"
    }, entries: { stan in
        guard let rz = nastrRazdely().first(where: { $0.id == id }) else { return [] }
        return razdelEntries(rz, stan)
    }, tap: { _, _ in })
}

private func ssylki(_ a: NastrAct) {
    let sheet = ActionSheetController(presentationData: a.pd)
    var links: [(title: String, username: String?, url: String)] = []
    if !SnowConfig.releasesChannelUsername.isEmpty {
        links.append((L("settings.channel"), SnowConfig.releasesChannelUsername, "https://t.me/" + SnowConfig.releasesChannelUsername))
    }
    if !SnowConfig.supportBotUsername.isEmpty {
        links.append((L("settings.bot"), SnowConfig.supportBotUsername, "https://t.me/" + SnowConfig.supportBotUsername))
    }
    if !SnowConfig.developerUsername.isEmpty {
        links.append((L("settings.developer"), SnowConfig.developerUsername, SnowConfig.developerUrl.isEmpty ? "https://t.me/" + SnowConfig.developerUsername : SnowConfig.developerUrl))
    }
    if !SnowConfig.siteUrl.isEmpty {
        links.append((L("settings.website"), nil, SnowConfig.siteUrl))
    }
    let items: [ActionSheetItem] = links.map { l in
        ActionSheetButtonItem(title: l.title, color: .accent, action: { [weak sheet] in
            sheet?.dismissAnimated()
            otkryt(a, username: l.username, url: l.url)
        })
    }
    sheet.setItemGroups([
        ActionSheetItemGroup(items: items),
        ActionSheetItemGroup(items: [ActionSheetButtonItem(title: L("sess.cancel"), color: .accent, font: .bold, action: { [weak sheet] in
            sheet?.dismissAnimated()
        })])
    ])
    a.present(sheet)
}

private func otkryt(_ a: NastrAct, username: String?, url: String) {
    let context = a.context
    let nav = a.controller?.navigationController as? NavigationController
    let open = {
        context.sharedContext.openExternalUrl(context: context, urlContext: .generic, url: url, forceExternal: false, presentationData: context.sharedContext.currentPresentationData.with { $0 }, navigationController: nav, dismissInput: {})
    }
    guard let username, !username.isEmpty, let nav else {
        open()
        return
    }
    let _ = (context.engine.peers.resolvePeerByName(name: username, referrer: nil)
    |> mapToSignal { r -> Signal<EnginePeer?, NoError> in
        guard case let .result(peer) = r else { return .complete() }
        return .single(peer)
    }
    |> take(1)
    |> deliverOnMainQueue).startStandalone(next: { [weak nav] peer in
        guard let nav else { return }
        if let peer {
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: nav, context: context, chatLocation: .peer(peer), keepStack: .always))
        } else {
            open()
        }
    })
}
