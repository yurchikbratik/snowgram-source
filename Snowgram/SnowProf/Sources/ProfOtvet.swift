/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import SnowStrings

public struct ProfOtvetStats: Equatable {
    public let theirs: Int32
    public let mine: Int32
    public let start: Int
    public let hours: Int

    public init(theirs: Int32, mine: Int32, start: Int, hours: Int) {
        self.theirs = theirs
        self.mine = mine
        self.start = start
        self.hours = hours
    }

    public static let empty = ProfOtvetStats(theirs: -1, mine: -1, start: -1, hours: 0)
}

public struct ProfOtvetMsg {
    public let timestamp: Int32
    public let incoming: Bool
    public var afterGap: Bool

    public init(timestamp: Int32, incoming: Bool, afterGap: Bool) {
        self.timestamp = timestamp
        self.incoming = incoming
        self.afterGap = afterGap
    }
}

public enum ProfOtvet {
    static let minMessages = 100
    static let minAnswers = 10
    static let maxGap: Int32 = 12 * 60 * 60

    private static let lock = NSLock()
    private static var values: [String: (stats: ProfOtvetStats, at: Date)] = [:]

    public static func cached(acc: Int64, peer: Int64) -> ProfOtvetStats? {
        lock.lock()
        defer { lock.unlock() }
        return values["\(acc):\(peer)"]?.stats
    }

    public static func fresh(acc: Int64, peer: Int64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let v = values["\(acc):\(peer)"] else { return false }
        return v.at.timeIntervalSinceNow > -600.0
    }

    @discardableResult
    public static func remember(acc: Int64, peer: Int64, _ stats: ProfOtvetStats) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let k = "\(acc):\(peer)"
        let changed = values[k]?.stats != stats
        values[k] = (stats, Date())
        return changed
    }

    public static func stats(_ msgs: [ProfOtvetMsg]) -> ProfOtvetStats {
        if msgs.count < minMessages { return .empty }
        let theirs = answers(msgs, byIncoming: true)
        let mine = answers(msgs, byIncoming: false)
        let w = window(msgs)
        return ProfOtvetStats(
            theirs: theirs.count >= minAnswers ? mean(theirs) : -1,
            mine: mine.count >= minAnswers ? mean(mine) : -1,
            start: w?.start ?? -1,
            hours: w?.hours ?? 0
        )
    }

    private static func answers(_ msgs: [ProfOtvetMsg], byIncoming: Bool) -> [Int32] {
        var out: [Int32] = []
        var since: Int32?
        var lastAsked: Int32 = 0
        for m in msgs {
            if m.afterGap { since = nil }
            if m.incoming == byIncoming {
                if let s = since {
                    let gap = m.timestamp - s
                    if gap >= 0 && gap <= maxGap { out.append(gap) }
                    since = nil
                }
            } else {
                if since == nil || m.timestamp - lastAsked > maxGap {
                    since = m.timestamp
                }
                lastAsked = m.timestamp
            }
        }
        return out
    }

    private static func mean(_ v: [Int32]) -> Int32 {
        var sum: Int64 = 0
        for x in v { sum += Int64(x) }
        return Int32(sum / Int64(v.count))
    }

    private static func window(_ msgs: [ProfOtvetMsg]) -> (start: Int, hours: Int)? {
        let cal = Calendar.current
        var counts = [Int](repeating: 0, count: 24)
        var total = 0
        for m in msgs where m.incoming {
            let h = cal.component(.hour, from: Date(timeIntervalSince1970: TimeInterval(m.timestamp)))
            if h >= 0 && h < 24 {
                counts[h] += 1
                total += 1
            }
        }
        if total < minMessages { return nil }
        for hours in 2 ... 6 {
            var bestStart = -1
            var best = 0
            for start in 0 ..< 24 {
                var sum = 0
                for o in 0 ..< hours { sum += counts[(start + o) % 24] }
                if sum > best {
                    best = sum
                    bestStart = start
                }
            }
            if bestStart >= 0 && best * 2 >= total { return (bestStart, hours) }
        }
        return nil
    }

    public static func theirsText(_ s: ProfOtvetStats, name: String) -> String? {
        s.theirs < 0 ? nil : name + " → " + format(s.theirs)
    }

    public static func mineText(_ s: ProfOtvetStats) -> String? {
        s.mine < 0 ? nil : L("prz.you") + " → " + format(s.mine)
    }

    public static func hoursText(_ s: ProfOtvetStats, twelveHour: Bool) -> String? {
        if s.start < 0 || s.hours <= 0 { return nil }
        return L("prz.fromTo", hour(s.start, end: false, twelveHour), hour((s.start + s.hours) % 24, end: true, twelveHour))
    }

    private static func hour(_ h: Int, end: Bool, _ twelveHour: Bool) -> String {
        if twelveHour {
            return "\(h % 12 == 0 ? 12 : h % 12) " + (h < 12 ? "AM" : "PM")
        }
        return h == 0 && end ? "24" : "\(h)"
    }

    public static func format(_ seconds: Int32) -> String {
        if seconds < 60 { return L("prz.underMinute") }
        let minutes = Int(seconds / 60)
        if minutes < 60 { return "\(minutes) " + L("sess.min") }
        let rest = minutes % 60
        let h = "\(minutes / 60) " + L("zvonok.h")
        return rest == 0 ? h : h + " \(rest) " + L("sess.min")
    }
}
