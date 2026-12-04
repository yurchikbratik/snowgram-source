/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import SnowStorage

public final class SnowSettings {
    public static let shared = SnowSettings()

    enum Value: Codable {
        case bool(Bool)
        case int(Int)
        case string(String)

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let v = try? c.decode(Bool.self) {
                self = .bool(v)
            } else if let v = try? c.decode(Int.self) {
                self = .int(v)
            } else {
                self = .string(try c.decode(String.self))
            }
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.singleValueContainer()
            switch self {
            case .bool(let v): try c.encode(v)
            case .int(let v): try c.encode(v)
            case .string(let v): try c.encode(v)
            }
        }
    }

    private static let on: Set<String> = [
        "readOnReply", "przKnopka", "udlShow", "udlLog", "udlKorzina", "udlSvoi", "udlMedia", "udlText",
        "udlArhiv", "udlPravki", "udlPyl", "udlAva", "udlBan", "udlMoiGrup", "odnRepeat", "zapShot",
        "fltrScam", "zamokFaceId", "voiceScreen", "camGallery", "camPreview", "emojiSuggest", "emojiAnim",
        "uvedUdlNoKanal", "profDc", "profId", "profReg", "profJoin", "profLastMsg", "profColorFull",
        "profContact", "menuFwdNoName", "menuCopyId", "menuSkrUser", "menuReadAll", "menuSaveImg",
        "menuSaveText", "cmAutoDel", "cmClearMine", "cmDeleted", "cmFirst", "cmHide", "cmLock", "cmNote",
        "cmRestore", "cmTgAutoDel", "cmTgBlock", "cmTgCall", "cmTgClear", "cmTgGift", "cmTgLeave",
        "cmTgMoney", "cmTgSearch", "cmTgSecret", "cmTgShare", "cmTgSharing", "cmTgStats", "cmTgTranslate",
        "cmTgWallpaper", "attachApp", "attachAudio", "attachContact", "attachFile", "attachGift",
        "attachLocation", "attachMoney", "attachPoll", "attachQuickReply", "attachRichText", "attachTodo",
        "botInspect", "tabsCalls", "tabsNews", "tabsTitles", "replyTime", "hideTips", "storyRepost",
        "fastDl", "upBoost"
    ]

    private static let nums: [String: Int] = ["udlProzrach": 35, "zamokRelock": 60]

    private static let keep: Set<String> = ["fltrHideList", "fltrMarkList", "uvedOnlineIds", "memberSort"]

    private let file = JSONFile<[String: Value]>(name: "settings.json", fallback: [:])
    private let lock = NSLock()
    private var observers: [Int: (String) -> Void] = [:]
    private var lastId = 0

    private init() {}

    @discardableResult
    public func observe(_ handler: @escaping (String) -> Void) -> Int {
        lock.lock()
        defer { lock.unlock() }
        lastId += 1
        observers[lastId] = handler
        return lastId
    }

    public func stopObserving(_ id: Int) {
        lock.lock()
        observers[id] = nil
        lock.unlock()
    }

    public func resetAll() {
        file.update { d in d = d.filter { SnowSettings.keep.contains($0.key) } }
        file.save()
        notify("")
    }

    private func bool(_ k: String) -> Bool {
        if case .bool(let v)? = file.value[k] { return v }
        return SnowSettings.on.contains(k)
    }

    private func int(_ k: String) -> Int {
        if case .int(let v)? = file.value[k] { return v }
        return SnowSettings.nums[k] ?? 0
    }

    private func str(_ k: String) -> String {
        if case .string(let v)? = file.value[k] { return v }
        return ""
    }

    private func put(_ k: String, _ v: Value) {
        file.update { $0[k] = v }
        file.save()
        notify(k)
    }

    private func notify(_ k: String) {
        lock.lock()
        let all = Array(observers.values)
        lock.unlock()
        if all.isEmpty { return }
        let call = { all.forEach { $0(k) } }
        if Thread.isMainThread { call() } else { DispatchQueue.main.async(execute: call) }
    }

    // MARK: - prizrak
    public var przMode: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var przReads: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var przTyping: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var przRec: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var przUpload: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var przOnline: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var przStories: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var readOnSend: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var readOnReply: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var alwaysOnline: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var randomOnline: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var przKnopka: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var przDefoltDone: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var storyStealth: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }

    // MARK: - udalennye
    public var udlShow: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var udlLog: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var udlKorzina: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var udlEffekt: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var udlSvoi: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var udlMedia: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var udlText: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var udlArhiv: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var udlPravki: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var udlBotPravka: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var udlPyl: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var udlAva: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var udlBan: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var udlMoiGrup: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var udlProzrach: Int { get { int(#function) } set { put(#function, .int(newValue)) } }
    public var udlEmoji: String { get { str(#function) } set { put(#function, .string(newValue)) } }

    public var odnRepeat: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var odnSave: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var odnPreload: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var odnVoice: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var odnForward: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }

    public var zapCopy: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var zapForward: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var zapCapture: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var zapShot: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var zapGif: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }

    public var skrBlok: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }

    public var fltrLinks: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var fltrScam: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var fltrHideList: String { get { str(#function) } set { put(#function, .string(newValue)) } }
    public var fltrMarkList: String { get { str(#function) } set { put(#function, .string(newValue)) } }

    public var zamokFaceId: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var zamokRelock: Int { get { int(#function) } set { put(#function, .int(newValue)) } }

    public var voiceScreen: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var voiceWarnUnknown: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var voiceConfirm: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var pauseMedia: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var pauseRec: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var roundBubbles: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var camGallery: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var camPreview: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }

    public var muzVideo: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }

    public var stikConfirm: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var stikGifConfirm: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var emojiSuggest: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var emojiAnim: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }

    public var uvedUdl: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var uvedUdlNoKanal: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var uvedUdlNoGrup: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var uvedSkrText: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var uvedOnlineIds: String { get { str(#function) } set { put(#function, .string(newValue)) } }

    public var profDc: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var profId: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var profReg: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var profJoin: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var profLastMsg: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var profColorFull: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var profContact: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideProfileGiftsTab: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideProfilePhone: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideProfilePostsTab: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var memberSort: Int { get { int(#function) } set { put(#function, .int(newValue)) } }

    public var menuFwdNoName: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var menuCopyId: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var menuSkrUser: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var menuReadAll: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var menuSaveImg: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var menuSaveText: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }

    public var cmAutoDel: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmClearMine: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmDeleted: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmFirst: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmHide: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmLock: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmNote: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmRestore: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmTgAutoDel: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmTgBlock: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmTgCall: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmTgClear: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmTgCustom: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmTgGift: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmTgLeave: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmTgMoney: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmTgSearch: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmTgSecret: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmTgShare: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmTgSharing: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmTgStats: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmTgTranslate: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var cmTgWallpaper: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }

    public var attachApp: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var attachAudio: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var attachContact: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var attachCustom: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var attachFile: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var attachGift: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var attachLocation: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var attachMoney: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var attachPoll: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var attachQuickReply: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var attachRichText: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var attachTodo: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }

    public var inpNoRec: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var inpNoAttach: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var inpNoEmoji: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var silentDefault: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var sendByEnter: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var dblTapEdit: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var noSpoilers: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var photoHq: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var photoSpoiler: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var inlineAsOwn: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var botInspect: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var selectLimit: Int { get { int(#function) } set { put(#function, .int(newValue)) } }

    public var tabsCustom: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var tabsHidden: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var tabsContacts: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var tabsCalls: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var tabsNews: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var tabsTitles: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var tabsSearch: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var tabsWide: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var tabsWidth: Int { get { int(#function) } set { put(#function, .int(newValue)) } }
    public var tabsHeight: Int { get { int(#function) } set { put(#function, .int(newValue)) } }

    public var darkenOutgoing: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var stockPill: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hlMentions: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var showForwards: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var showUsername: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var replyTime: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var showSeconds: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var outgoingStyle: Int { get { int(#function) } set { put(#function, .int(newValue)) } }

    public var hideTime: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideViews: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideReactions: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideReport: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideStars: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideWallet: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideTips: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideEditedMark: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideBubbleTail: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideGiftButton: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideGifts: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideMsgShare: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hidePostAuthor: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideScrollDown: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideServiceJoin: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideServicePhoto: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideServicePin: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var hideStoriesPanel: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }

    public var noChatSwipe: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var noSwipeLeft: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var noSwipeRight: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var noCamSwipe: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var noPullChannel: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var noPullTopic: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var noSimilar: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var storyNoSwipe: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var storyRepost: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }

    public var fastDl: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }
    public var upBoost: Bool { get { bool(#function) } set { put(#function, .bool(newValue)) } }

}
