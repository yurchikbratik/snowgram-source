/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import SnowSettings
import SnowStrings
import SnowTools
import SnowUdl
import SnowMenu
import SnowList
import SnowListUI
import SnowSkr
import SnowZamok
import SnowChatUI
import SnowProfUI
import SnowUved
import SnowUvedUI
import SnowZashita

enum NastrKind {
    case sub, toggle, action, slider
}

struct NastrPolzunok {
    let min: Int
    let max: Int
    let step: Int
    let suffix: String
    let zero: Int?
    let labels: [Int: String]
    let key: ReferenceWritableKeyPath<SnowSettings, Int>
}

final class NastrRow {
    let id: String
    let kind: NastrKind
    let title: String
    var when: () -> Bool = { true }
    var get: () -> Bool = { false }
    var set: (Bool) -> Void = { _ in }
    var restart = false
    var value: () -> String = { "" }
    var tap: (NastrAct) -> Void = { _ in }
    var polzunok: NastrPolzunok?

    init(_ id: String, _ kind: NastrKind, _ title: String) {
        self.id = id
        self.kind = kind
        self.title = title
    }

    var number: Int {
        guard let p = polzunok else { return 0 }
        let v = SnowSettings.shared[keyPath: p.key]
        if v == 0, let z = p.zero { return z }
        return Swift.max(p.min, Swift.min(p.max, v))
    }

    var numberText: String {
        if polzunok?.key == \SnowSettings.tabsWidth && SnowSettings.shared.tabsWidth == 0 { return L("chat.default") }
        return ""
    }

    func slide(_ v: Int) {
        guard let p = polzunok else { return }
        if p.key != \SnowSettings.tabsWidth, let z = p.zero, v == z {
            SnowSettings.shared[keyPath: p.key] = 0
        } else {
            SnowSettings.shared[keyPath: p.key] = v
        }
    }
}

struct NastrRazdel {
    let id: String
    let title: String
    let rows: [NastrRow]
}

private let s = SnowSettings.shared

private func sub(_ t: String) -> NastrRow {
    NastrRow("", .sub, L(t))
}

private func tg(_ t: String, _ k: ReferenceWritableKeyPath<SnowSettings, Bool>, restart: Bool = false, when: @escaping () -> Bool = { true }) -> NastrRow {
    let r = NastrRow("\(k.hashValue)", .toggle, L(t))
    r.get = { s[keyPath: k] }
    r.set = { s[keyPath: k] = $0 }
    r.restart = restart
    r.when = when
    return r
}

private func act(_ id: String, _ t: String, value: @escaping () -> String = { "" }, when: @escaping () -> Bool = { true }, tap: @escaping (NastrAct) -> Void) -> NastrRow {
    let r = NastrRow(id, .action, L(t))
    r.value = value
    r.when = when
    r.tap = tap
    return r
}

private func sl(_ t: String, _ k: ReferenceWritableKeyPath<SnowSettings, Int>, _ min: Int, _ max: Int, step: Int = 1, suffix: String = "", zero: Int? = nil, labels: [Int: String] = [:], when: @escaping () -> Bool = { true }) -> NastrRow {
    let r = NastrRow("\(k.hashValue)", .slider, L(t))
    r.polzunok = NastrPolzunok(min: min, max: max, step: step, suffix: suffix, zero: zero, labels: labels, key: k)
    r.when = when
    return r
}

private func num(_ n: Int) -> String {
    n == 0 ? "" : "\(n)"
}

func nastrRazdely() -> [NastrRazdel] {
    return [
        NastrRazdel(id: "ghost", title: L("settings.ghostMode"), rows: [
            tg("settings.enableGhost", \.przMode),
            tg("settings.hideOnline", \.przOnline, when: { s.przMode }),
            tg("settings.hideRead", \.przReads, when: { s.przMode }),
            tg("settings.hideTyping", \.przTyping, when: { s.przMode }),
            tg("settings.hideRecording", \.przRec, when: { s.przMode }),
            tg("settings.hideUpload", \.przUpload, when: { s.przMode }),
            tg("settings.hideStory", \.przStories, when: { s.przMode }),
            tg("settings.markRead", \.readOnReply, when: { s.przMode && s.przReads }),
            tg("settings.markReadSending", \.readOnSend, when: { s.przMode && s.przReads }),
            sub("settings.onlineStatus"),
            online("settings.alwaysOnline", \.alwaysOnline, \.randomOnline),
            online("settings.appearDisappear", \.randomOnline, \.alwaysOnline),
            tg("settings.ghostButton", \.przKnopka)
        ]),
        NastrRazdel(id: "deleted", title: L("settings.deletedEdited"), rows: [
            tg("settings.keepDeleted", \.udlShow),
            tg("settings.logDeleted", \.udlLog),
            sl("settings.deletedMessage", \.udlProzrach, 0, 90, step: 5, suffix: "%", when: { s.udlShow }),
            tg("settings.showTrash", \.udlKorzina, when: { s.udlShow }),
            act("deletedEmojiId", "settings.ownTrash", value: { String(Udl.emojiId) }, when: { s.udlKorzina && s.udlShow }, tap: korzina),
            tg("settings.messageDeletion", \.udlEffekt, when: { s.udlShow }),
            tg("settings.showMy", \.udlSvoi, when: { s.udlShow }),
            tg("settings.archiveDeleted", \.udlMedia, when: { s.udlShow }),
            tg("settings.includeText", \.udlText),
            tg("settings.copyCleared", \.udlArhiv),
            sub("lok.editedMessages"),
            tg("settings.saveMessage", \.udlPravki),
            tg("settings.hideEdited", \.udlBotPravka),
            sub("settings.viewOnce"),
            tg("settings.replayView", \.odnRepeat),
            tg("settings.allowSaving", \.odnSave),
            tg("settings.preDownload", \.odnPreload),
            tg("settings.sendVoice", \.odnVoice),
            tg("settings.forwardDownloaded", \.odnForward),
            sub("settings.protectedChats"),
            tg("settings.copyProtected", \.zapCopy),
            tg("settings.forwardProtected", \.zapForward),
            tg("settings.saveShare", \.zapCapture),
            tg("settings.doNot", \.zapShot),
            tg("settings.saveGifs", \.zapGif)
        ]),
        NastrRazdel(id: "downloads", title: L("settings.downloadSpeed"), rows: [
            tg("settings.maximumSpeed", \.fastDl),
            tg("settings.uploadBoost", \.upBoost)
        ]),
        NastrRazdel(id: "input", title: L("settings.inputBar"), rows: [
            tg("settings.hideVoice", \.inpNoRec),
            tg("settings.hidePaperclip", \.inpNoAttach),
            tg("settings.hideEmoji", \.inpNoEmoji)
        ]),
        NastrRazdel(id: "actions", title: L("settings.messageMenu"), rows: [
            sub("settings.menuItems"),
            tg("settings.forwardAnonymously", \.menuFwdNoName),
            tg("settings.copyId", \.menuCopyId),
            tg("settings.hideUser", \.menuSkrUser),
            tg("settings.saveTxt", \.menuSaveText),
            tg("settings.saveImage", \.menuSaveImg),
            tg("settings.hideReport", \.hideReport),
            sub("settings.actions"),
            tg("settings.doubleTap", \.dblTapEdit),
            tg("settings.botButton", \.botInspect),
            sl("settings.mostMessages", \.selectLimit, 10, 1000, step: 10, zero: 1000, labels: [1000: L("settings.noLimit")])
        ]),
        NastrRazdel(id: "chatmenu", title: L("settings.chatMenu"), rows: [
            sub("settings.menuItems"),
            tg("settings.chatNote", \.cmNote),
            tg("settings.jumpFirst", \.cmFirst),
            tg("settings.deletedMessages", \.cmDeleted),
            tg("settings.restoreConversation", \.cmRestore),
            tg("settings.hideUser", \.cmHide),
            tg("settings.deleteAll", \.cmClearMine),
            tg("settings.autoDeleteMy", \.cmAutoDel),
            act("autoDeleteChats", "settings.chatsAuto", tap: { a in a.push(avtoudlScreen(context: a.context)) }),
            tg("settings.telegramItems", \.cmTgCustom),
            tg("settings.call", \.cmTgCall, when: { s.cmTgCustom }),
            tg("settings.search", \.cmTgSearch, when: { s.cmTgCustom }),
            tg("settings.wallpaper", \.cmTgWallpaper, when: { s.cmTgCustom }),
            tg("settings.autoDelete", \.cmTgAutoDel, when: { s.cmTgCustom }),
            tg("settings.restrictSaving", \.cmTgSharing, when: { s.cmTgCustom }),
            tg("settings.clearHistory", \.cmTgClear, when: { s.cmTgCustom }),
            tg("settings.block", \.cmTgBlock, when: { s.cmTgCustom }),
            tg("settings.gift", \.cmTgGift, when: { s.cmTgCustom }),
            tg("settings.shareContact", \.cmTgShare, when: { s.cmTgCustom }),
            tg("settings.secretChat", \.cmTgSecret, when: { s.cmTgCustom }),
            tg("settings.translate", \.cmTgTranslate, when: { s.cmTgCustom }),
            tg("settings.statistics", \.cmTgStats, when: { s.cmTgCustom }),
            tg("settings.sendMoney", \.cmTgMoney, when: { s.cmTgCustom }),
            tg("settings.leave", \.cmTgLeave, when: { s.cmTgCustom })
        ]),
        NastrRazdel(id: "transcribe", title: L("settings.voiceMessages"), rows: [
            sub("settings.sendingVoice"),
            tg("settings.confirmBeforeSendingVoice", \.voiceConfirm),
            tg("settings.warnBefore", \.voiceWarnUnknown)
        ]),
        NastrRazdel(id: "music", title: L("udl.music"), rows: [
            tg("settings.videoDoes", \.muzVideo),
            tg("settings.recordingDoes", \.pauseRec),
            tg("settings.voiceMessagesDo", \.pauseMedia)
        ]),
        NastrRazdel(id: "stickers", title: L("settings.stickersGifs"), rows: [
            tg("settings.emojiSuggestions", \.emojiSuggest),
            tg("settings.emojiAnimation", \.emojiAnim),
            sub("settings.photoSending"),
            tg("settings.alwaysSend", \.photoSpoiler),
            tg("settings.sendPhotos", \.photoHq)
        ]),
        NastrRazdel(id: "bubbles", title: L("settings.messageLook"), rows: [
            sub("settings.whatMessage"),
            tg("settings.removeSpoilers", \.noSpoilers),
            tg("settings.hideEditedMark", \.hideEditedMark),
            tg("settings.hideMessageTime", \.hideTime),
            tg("settings.showSeconds", \.showSeconds, when: { !s.hideTime }),
            tg("settings.hidePost", \.hideViews),
            tg("settings.showShare", \.showForwards),
            tg("settings.hidePostAuthor", \.hidePostAuthor),
            tg("settings.hideReactions", \.hideReactions),
            tg("settings.hideMessageShare", \.hideMsgShare),
            tg("settings.highlightMentions", \.hlMentions),
            sub("settings.shapeDensity"),
            tg("settings.removeMessage", \.hideBubbleTail),
            tg("settings.gifsPictures", \.inlineAsOwn),
            tg("settings.roundMessage", \.roundBubbles, restart: true),
            tg("settings.darkenMy", \.darkenOutgoing),
            sub("settings.sending"),
            tg("settings.sendReturn", \.sendByEnter),
            tg("settings.sendMessages", \.silentDefault),
            act("defaultOutgoingStyle", "settings.defaultStyle", value: { MenuStyle.title(s.outgoingStyle) }, tap: { a in
                a.choice(L("settings.defaultStyle"), (0 ..< MenuStyle.count).map { (title: MenuStyle.title($0), value: $0) }, current: s.outgoingStyle) { v in
                    s.outgoingStyle = v
                    a.refresh()
                }
            }),
            tg("settings.confirmBeforeSending", \.stikConfirm),
            tg("settings.confirmBefore", \.stikGifConfirm)
        ]),
        NastrRazdel(id: "appearance", title: L("settings.appearance"), rows: [
            tg("settings.hideScroll", \.hideScrollDown),
            tg("settings.cameraGallery", \.camGallery),
            tg("settings.cameraPreview", \.camPreview, when: { s.camGallery }),
            tg("settings.disableSwipeArchive", \.noChatSwipe, restart: true),
            tg("settings.disableSwipeRight", \.noSwipeRight, restart: true),
            tg("settings.disableSwipe", \.noSwipeLeft, restart: true),
            tg("settings.disableSwipeCamera", \.noCamSwipe),
            tg("settings.disablePull", \.noPullChannel),
            tg("settings.disablePullDown", \.noPullTopic),
            act("stockPill", "settings.pill", value: { s.stockPill ? "Telegram" : "Snowgram" }, tap: { a in
                a.choice(L("settings.pill"), [(title: "Snowgram", value: 0), (title: "Telegram", value: 1)], current: s.stockPill ? 1 : 0) { v in
                    s.stockPill = v == 1
                }
            }),
            tg("settings.profileColour", \.profColorFull),
            tg("settings.customizeTab", \.tabsCustom),
            tg("settings.hideTab", \.tabsHidden, when: { s.tabsCustom }),
            tg("settings.contactsTab", \.tabsContacts, when: { s.tabsCustom }),
            tg("settings.callsTab", \.tabsCalls, when: { s.tabsCustom }),
            tg("settings.newsTab", \.tabsNews, when: { s.tabsCustom }),
            tg("settings.tabNames", \.tabsTitles, when: { s.tabsCustom }),
            tg("settings.searchButton", \.tabsSearch, when: { s.tabsCustom }),
            tg("settings.wideTab", \.tabsWide, when: { s.tabsCustom }),
            sl("settings.tabBarWidth", \.tabsWidth, ListTabs.widthRange.lowerBound, ListTabs.widthRange.upperBound, step: 5, suffix: "%", zero: 100, when: { s.tabsCustom }),
            sl("settings.tabBar", \.tabsHeight, ListTabs.heightRange.lowerBound, ListTabs.heightRange.upperBound, step: 5, suffix: "%", zero: 100, when: { s.tabsCustom }),
            tg("settings.customizeAttachment", \.attachCustom),
            tg("udl.file", \.attachFile, when: { s.attachCustom }),
            tg("settings.location", \.attachLocation, when: { s.attachCustom }),
            tg("udl.contact", \.attachContact, when: { s.attachCustom }),
            tg("udl.poll", \.attachPoll, when: { s.attachCustom }),
            tg("udl.music", \.attachAudio, when: { s.attachCustom }),
            tg("settings.checklist", \.attachTodo, when: { s.attachCustom }),
            tg("settings.gift", \.attachGift, when: { s.attachCustom }),
            tg("settings.money", \.attachMoney, when: { s.attachCustom }),
            tg("settings.quickReply", \.attachQuickReply, when: { s.attachCustom }),
            tg("settings.text", \.attachRichText, when: { s.attachCustom }),
            tg("settings.miniApps", \.attachApp, when: { s.attachCustom }),
            tg("settings.dustMessage", \.udlPyl),
            tg("settings.voiceEffect", \.voiceScreen)
        ]),
        NastrRazdel(id: "chats", title: L("settings.peopleProfiles"), rows: [
            sub("settings.peopleGroups"),
            tg("settings.hideMessages", \.skrBlok),
            act("deleteAvatars", "settings.deleteAllMy", tap: avatarki),
            act("shadowBanUserIds", "settings.hiddenBlocked", value: { chatBanValue() }, tap: { a in a.push(chatBanScreen(context: a.context)) }),
            tg("settings.keepHistory", \.udlBan),
            tg("settings.hidePhone", \.hideProfilePhone),
            tg("settings.showUsername", \.showUsername, restart: true),
            sub("settings.profile"),
            tg("settings.showTelegram", \.profId),
            tg("settings.showProfile", \.profDc),
            tg("settings.showWhether", \.profContact),
            tg("settings.showPeople", \.profJoin),
            tg("settings.showApproximate", \.profReg),
            tg("settings.goLast", \.profLastMsg),
            tg("settings.keepAvatars", \.udlAva),
            tg("settings.hidePosts", \.hideProfilePostsTab),
            tg("settings.replyTime", \.replyTime),
            tg("settings.myMessages", \.udlMoiGrup)
        ]),
        NastrRazdel(id: "clutter", title: L("settings.adsClutter"), rows: [
            sub("lok.stories"),
            tg("settings.hideStories", \.hideStoriesPanel, restart: true),
            tg("settings.noSwipe", \.storyNoSwipe),
            tg("settings.repostStory", \.storyRepost),
            sub("settings.channels"),
            tg("settings.hideSimilar", \.noSimilar),
            sub("settings.serviceMessages"),
            tg("settings.hideJoined", \.hideServiceJoin),
            tg("settings.hidePinned", \.hideServicePin),
            tg("settings.hideNew", \.hideServicePhoto),
            sub("settings.trapLinks"),
            tg("settings.hideScam", \.fltrScam),
            sub("settings.wordFilter"),
            act("filterHide", "settings.wordsHide", value: { chatSlovaValue(hide: true) }, tap: { a in a.push(chatSlovaScreen(context: a.context, hide: true)) }),
            tg("settings.hideMessagesLinks", \.fltrLinks),
            act("filterMark", "settings.wordsMark", value: { chatSlovaValue(hide: false) }, tap: { a in a.push(chatSlovaScreen(context: a.context, hide: false)) }),
            tg("settings.hideTelegram", \.hideTips, restart: true)
        ]),
        NastrRazdel(id: "premium", title: L("settings.premiumStars"), rows: [
            sub("settings.hideInterface"),
            tg("settings.hideStars", \.hideStars),
            tg("settings.hideTon", \.hideWallet)
        ]),
        NastrRazdel(id: "gifts", title: L("znak.gifts"), rows: [
            sub("settings.removeInterface"),
            tg("settings.hideGifts", \.hideGifts),
            tg("settings.hideGift", \.hideGiftButton),
            tg("settings.hideGiftsTab", \.hideProfileGiftsTab)
        ]),
        NastrRazdel(id: "notifications", title: L("settings.notifications"), rows: [
            tg("settings.hideMessage", \.uvedSkrText),
            tg("settings.notifyMessages", \.uvedUdl),
            tg("settings.notChannels", \.uvedUdlNoKanal, when: { s.uvedUdl }),
            tg("settings.notGroups", \.uvedUdlNoGrup, when: { s.uvedUdl }),
            act("onlineNotifyPeers", "settings.notifySomeone", value: { num(Uved.onlineIds.count) }, tap: { a in
                a.push(uvedOnlinePicker(context: a.context, done: a.refresh))
            })
        ]),
        NastrRazdel(id: "security", title: L("settings.backupCleanup"), rows: [
            sub("settings.chatLock"),
            tg("settings.unlockFace", \.zamokFaceId, when: { Zamok.shared.hasCode }),
            act("chatLockCode", "settings.codeLocked", value: { zamokCodeValue() }, tap: { a in
                zamokCodeTap(context: a.context, controller: a.controller, refresh: a.refresh)
            }),
            act("chatLockRelock", "settings.lockAgain", value: { zamokRelockTitle(s.zamokRelock) }, when: { Zamok.shared.hasCode }, tap: { a in
                zamokRelockTap(context: a.context, controller: a.controller, refresh: a.refresh)
            }),
            act("chatLockList", "settings.lockedChats", value: { zamokListValue() }, when: { Zamok.shared.hasCode || !Zamok.shared.lockedIds().isEmpty }, tap: { a in
                zamokListTap(context: a.context, controller: a.controller)
            })
        ]),
        NastrRazdel(id: "troubleshoot", title: L("settings.troubleshooting"), rows: [
            act("resetSettings", "settings.resetSettings", tap: { a in ToolsReset.settings(a.host) }),
            act("resetMetadata", "settings.resetMetadata", tap: { a in ToolsReset.metadata(a.host) }),
            act("resetAll", "settings.resetAll", tap: { a in ToolsReset.everything(a.host) })
        ])
    ]
}

private func online(_ t: String, _ k: ReferenceWritableKeyPath<SnowSettings, Bool>, _ other: ReferenceWritableKeyPath<SnowSettings, Bool>) -> NastrRow {
    let r = tg(t, k)
    r.set = { v in
        if v && s[keyPath: other] { s[keyPath: other] = false }
        s[keyPath: k] = v
    }
    return r
}

private func korzina(_ a: NastrAct) {
    let ask = {
        a.text(L("udl.trashEmoji"), value: Udl.customEmoji.map { String($0) } ?? "", placeholder: String(Udl.defaultEmoji), limit: 40, hint: L("udl.emptyBrings")) { t in
            guard let t else { return }
            let v = t.trimmingCharacters(in: .whitespacesAndNewlines)
            if v.isEmpty {
                s.udlEmoji = ""
                a.refresh()
                return
            }
            guard let id = Udl.parseEmoji(v) else {
                a.message(L("udl.emojiId"))
                return
            }
            s.udlEmoji = id == Udl.defaultEmoji ? "" : String(id)
            a.refresh()
        }
    }
    if Udl.customEmoji == nil {
        ask()
        return
    }
    a.choice(L("sess.now") + " " + String(Udl.emojiId), [(title: L("udl.changeId"), value: 1), (title: L("udl.reset"), value: 2)], current: 0) { v in
        if v == 1 {
            ask()
        } else {
            s.udlEmoji = ""
            a.refresh()
        }
    }
}

private func avatarki(_ a: NastrAct) {
    a.confirm(L("settings.deleteAllMy"), L("zvonok.everyProfile"), ok: L("zvonok.delete")) {
        profDeleteAvatars(context: a.context) { removed, ok in
            a.message(ok ? L("zvonok.deleted") + " \(removed)" : L("zvonok.couldNot") + ", " + L("zvonok.deleted2") + " \(removed)")
        }
    }
}

private var attached = false

public func nastrAttach() {
    if attached { return }
    attached = true
    let apply = {
        if s.przDefoltDone || !s.przMode { return }
        s.przDefoltDone = true
        s.przReads = true
        s.przTyping = true
        s.przRec = true
        s.przUpload = true
        s.przOnline = true
        s.przStories = true
    }
    apply()
    s.observe { k in
        if k == "przMode" { apply() }
    }
}
