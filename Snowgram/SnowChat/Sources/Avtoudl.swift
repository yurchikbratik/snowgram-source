import Foundation
import SnowStorage
import SnowStrings

public enum Avtoudl {
    public struct Rule: Codable, Equatable {
        public var accountId: Int64?
        public var peerId: Int64
        public var seconds: Int
        public var since: Int32
    }

    private static let file = JSONFile<[Rule]>(name: "auto_delete.json", fallback: [])
    private static let lock = NSLock()
    private static var observers: [Int: () -> Void] = [:]
    private static var lastId = 0

    // v minutah
    public static let choices: [Int] = [0, 1, 5, 15, 30, 60, 360, 1440, 10080]

    public static func title(minutes: Int) -> String {
        switch minutes {
        case 0: return L("lok.off")
        case 1: return L("zvonok.after1")
        case 5: return L("zvonok.after5")
        case 15: return L("zvonok.after15")
        case 30: return L("obsh.after30")
        case 60: return L("obsh.after1Hour")
        case 360: return L("obsh.after6")
        case 1440: return L("obsh.after1")
        case 10080: return L("obsh.after1Week")
        default: return String(minutes)
        }
    }

    public static func seconds(acc: Int64, peer: Int64) -> Int {
        let rules = file.value
        return rules.first(where: { $0.peerId == peer && $0.accountId == acc })?.seconds ?? rules.first(where: { $0.peerId == peer && $0.accountId == nil })?.seconds ?? 0
    }

    public static func set(acc: Int64, peer: Int64, seconds: Int) {
        file.update { rules in
            rules.removeAll { $0.peerId == peer && ($0.accountId == nil || $0.accountId == acc) }
            if seconds > 0 {
                rules.append(Rule(accountId: acc, peerId: peer, seconds: seconds, since: Int32(clamping: Int(Date().timeIntervalSince1970))))
            }
        }
        file.save()
        notify()
    }

    public static func rules(acc: Int64) -> [Rule] {
        let rules = file.value
        let own = Set(rules.filter { $0.accountId == acc }.map(\.peerId))
        return rules.filter { $0.accountId == acc || ($0.accountId == nil && !own.contains($0.peerId)) }
    }

    public static func claim(acc: Int64, peer: Int64) -> Bool {
        var claimed = false
        file.update { rules in
            if rules.contains(where: { $0.peerId == peer && $0.accountId == acc }) {
                rules.removeAll { $0.peerId == peer && $0.accountId == nil }
                claimed = true
            } else if let i = rules.firstIndex(where: { $0.peerId == peer && $0.accountId == nil }) {
                rules[i].accountId = acc
                claimed = true
            }
        }
        if claimed {
            file.save()
            notify()
        }
        return claimed
    }

    public static func observe(_ f: @escaping () -> Void) -> Int {
        lock.lock()
        defer { lock.unlock() }
        lastId += 1
        observers[lastId] = f
        return lastId
    }

    public static func stopObserving(_ id: Int) {
        lock.lock()
        observers[id] = nil
        lock.unlock()
    }

    private static func notify() {
        lock.lock()
        let all = Array(observers.values)
        lock.unlock()
        all.forEach { $0() }
    }
}
