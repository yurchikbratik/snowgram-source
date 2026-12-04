/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import TelegramCore
import SnowSettings
import SnowStrings

public enum MenuStyle {
    public static let count = 7

    public static func title(_ v: Int) -> String {
        switch v {
        case 1: return L("zvonok.bold")
        case 2: return L("zvonok.italic")
        case 3: return L("zvonok.monospace")
        case 4: return L("zvonok.strikethrough")
        case 5: return L("zvonok.spoiler")
        case 6: return L("zvonok.quote")
        default: return L("lok.plain")
        }
    }

    public static func apply(_ message: EnqueueMessage) -> EnqueueMessage {
        let style = SnowSettings.shared.outgoingStyle
        guard style > 0, case let .message(text, attributes, _, _, _, _, _, _, _, _) = message else { return message }
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.hasPrefix("/") { return message }
        let type: MessageTextEntityType
        switch style {
        case 1: type = .Bold
        case 2: type = .Italic
        case 3: type = .Code
        case 4: type = .Strikethrough
        case 5: type = .Spoiler
        case 6: type = .BlockQuote(isCollapsed: false)
        default: return message
        }
        let length = (text as NSString).length
        let old = attributes.compactMap { $0 as? TextEntitiesMessageAttribute }.first?.entities ?? []
        for e in old {
            if e.range == 0 ..< length && e.type == type { return message }
            if style == 6 {
                switch e.type {
                case .BlockQuote, .Pre: return message
                default: break
                }
            }
        }
        let entities = old + [MessageTextEntity(range: 0 ..< length, type: type)]
        return message.withUpdatedAttributes { attributes in
            var a = attributes
            a.removeAll { $0 is TextEntitiesMessageAttribute }
            a.append(TextEntitiesMessageAttribute(entities: entities))
            return a
        }
    }
}

public enum MenuAttach {
    public static func hidden(_ key: String) -> Bool {
        let s = SnowSettings.shared
        guard s.attachCustom else { return false }
        switch key.hasPrefix("app_") ? "app" : key {
        case "file": return !s.attachFile
        case "location": return !s.attachLocation
        case "contact": return !s.attachContact
        case "poll": return !s.attachPoll
        case "audio": return !s.attachAudio
        case "todo": return !s.attachTodo
        case "gift": return !s.attachGift
        case "money": return !s.attachMoney
        case "quickReply": return !s.attachQuickReply
        case "richText": return !s.attachRichText
        case "app": return !s.attachApp
        default: return false
        }
    }
}

public enum MenuBot {
    private static func callback(_ data: Data) -> String {
        if let text = String(data: data, encoding: .utf8), !text.contains("\u{FFFD}"), !text.unicodeScalars.contains(where: { $0.value < 32 && $0 != "\n" && $0 != "\t" }) {
            return text
        }
        return data.map { String(format: "%02x", $0) }.joined()
    }

    public static func describe(_ button: ReplyMarkupButton) -> (text: String, copy: String)? {
        let pair: (String, String)
        switch button.action {
        case let .callback(_, data):
            pair = ("callback_data", callback(data.makeData()))
        case let .url(url), let .urlAuth(url, _):
            pair = ("url", url)
        case let .switchInline(_, query, _):
            pair = ("switch_inline_query", query)
        case let .openWebView(url, _):
            pair = ("web_app_url", url)
        case let .copyText(payload):
            pair = ("copy_text", payload)
        default:
            return nil
        }
        if pair.1.isEmpty { return nil }
        return (pair.0 + ":\n" + pair.1, pair.1)
    }
}

public struct MenuAction {
    public let title: String
    public let icon: String
    public let action: () -> Void

    public init(title: String, icon: String, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.action = action
    }
}

public enum MenuHooks {
    public static var chatActions: ((_ peer: Int64, _ presenter: AnyObject) -> [MenuAction])?
}
