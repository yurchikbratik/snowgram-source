/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import UserNotifications
import SnowSettings
import SnowStrings

public enum Uved {
    public static var authorHidden: (Int64) -> Bool = { _ in false }
    public static var textHidden: (String) -> Bool = { _ in false }

    public static func maskedBody(category: String, message: String) -> String {
        switch category {
        case "t", "str": return L("uved.newReaction")
        case "st": return L("uved.newStory")
        default: return message
        }
    }

    public static func masked(_ content: UNNotificationContent, locked: Bool) -> UNMutableNotificationContent {
        let m = UNMutableNotificationContent()
        m.title = locked ? content.title : "Snowgram"
        m.body = maskedBody(category: content.categoryIdentifier, message: L(locked ? "uved.newMessage" : "uved.youHave"))
        m.threadIdentifier = content.threadIdentifier
        m.sound = content.sound
        m.badge = content.badge
        m.categoryIdentifier = locked && content.categoryIdentifier.hasSuffix("Media") ? "" : content.categoryIdentifier
        m.userInfo = content.userInfo
        return m
    }

    public static func hidesText(sender: Int64, text: String?) -> Bool {
        if authorHidden(sender) { return true }
        guard let text, !text.isEmpty else { return false }
        return textHidden(text)
    }

    public static var onlineIds: [Int64] {
        get {
            var res: [Int64] = []
            for part in SnowSettings.shared.uvedOnlineIds.split(separator: ",") {
                if let v = Int64(part), !res.contains(v) { res.append(v) }
            }
            return res
        }
        set {
            SnowSettings.shared.uvedOnlineIds = newValue.map { String($0) }.joined(separator: ",")
        }
    }
}
