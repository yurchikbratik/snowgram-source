/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import SnowSettings

public enum Prz {
    public enum Action {
        case read, typing, rec, upload
    }

    public static func hides(_ action: Action, peer: Int64, acc: Int64) -> Bool {
        if PrzChats.shared.has(peer, acc: acc) {
            return true
        }
        let s = SnowSettings.shared
        guard s.przMode else { return false }
        switch action {
        case .read: return s.przReads
        case .typing: return s.przTyping
        case .rec: return s.przRec
        case .upload: return s.przUpload
        }
    }

    public static var hidesReads: Bool {
        SnowSettings.shared.przMode && SnowSettings.shared.przReads
    }

    public static func hidesRead(peer: Int64) -> Bool {
        hidesReads || PrzChats.shared.hasAnywhere(peer)
    }

    public static var hidesOnline: Bool {
        SnowSettings.shared.przMode && SnowSettings.shared.przOnline && !inCall
    }

    private static let callLock = NSLock()
    private static var calls = Set<AnyHashable>()
    public static let callNotification = Notification.Name("snow.prz.call")

    public static var inCall: Bool {
        callLock.lock()
        defer { callLock.unlock() }
        return !calls.isEmpty
    }

    public static func setCall(_ id: AnyHashable, active: Bool) {
        callLock.lock()
        let was = !calls.isEmpty
        if active { calls.insert(id) } else { calls.remove(id) }
        let changed = was != !calls.isEmpty
        callLock.unlock()
        if changed { NotificationCenter.default.post(name: callNotification, object: nil) }
    }

    public static func affectsPresence(_ key: String) -> Bool {
        key.isEmpty || key == "alwaysOnline" || key == "randomOnline" || key == "przOnline" || key == "przMode"
    }

    public static var hidesStories: Bool {
        let s = SnowSettings.shared
        return s.storyStealth || (s.przMode && s.przStories)
    }

    public static func readOnSend(reply: Bool, peer: Int64, acc: Int64) -> Bool {
        let s = SnowSettings.shared
        if !s.przMode || !s.przReads || PrzChats.shared.has(peer, acc: acc) {
            return false
        }
        return s.readOnSend || (reply && s.readOnReply)
    }

    public static func forcedOnline() -> Bool? {
        let s = SnowSettings.shared
        if s.alwaysOnline || inCall { return true }
        guard s.randomOnline else { return nil }
        let minute = Int(Date().timeIntervalSince1970) / 60
        return (minute * 7919) % 13 < 6
    }
}
