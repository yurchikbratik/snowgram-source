import Foundation
import SnowSettings

public final class ChatSlova {
    public static let empty = ChatSlova(regex: nil, lines: 0)

    public let regex: NSRegularExpression?
    public let lines: Int

    private init(regex: NSRegularExpression?, lines: Int) {
        self.regex = regex
        self.lines = lines
    }

    public static func valid(_ line: String) -> Bool {
        if line.count > 2 && line.hasPrefix("/") && line.hasSuffix("/") {
            return (try? NSRegularExpression(pattern: String(line.dropFirst().dropLast()), options: [])) != nil
        }
        return true
    }

    public static func parse(_ text: String) -> ChatSlova {
        var parts: [String] = []
        var lines = 0
        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }
            if line.count > 2 && line.hasPrefix("/") && line.hasSuffix("/") {
                let expr = String(line.dropFirst().dropLast())
                if (try? NSRegularExpression(pattern: expr, options: [])) != nil {
                    parts.append("(?:" + expr + ")")
                    lines += 1
                }
            } else {
                parts.append(NSRegularExpression.escapedPattern(for: line))
                lines += 1
            }
        }
        guard !parts.isEmpty, let regex = try? NSRegularExpression(pattern: parts.joined(separator: "|"), options: [.caseInsensitive]) else {
            return .empty
        }
        return ChatSlova(regex: regex, lines: lines)
    }

    public func matches(_ text: String) -> Bool {
        guard let regex else { return false }
        return regex.firstMatch(in: text, options: [], range: NSRange(location: 0, length: (text as NSString).length)) != nil
    }

    private static let lock = NSLock()
    private static var cache: [Bool: (text: String, rules: ChatSlova)] = [:]

    private static func rules(hide: Bool) -> ChatSlova {
        let text = hide ? SnowSettings.shared.fltrHideList : SnowSettings.shared.fltrMarkList
        lock.lock()
        defer { lock.unlock() }
        if let c = cache[hide], c.text == text {
            return c.rules
        }
        let r = parse(text)
        cache[hide] = (text, r)
        return r
    }

    public static var hide: ChatSlova { rules(hide: true) }
    public static var mark: ChatSlova { rules(hide: false) }

    public static func lines(hide: Bool) -> [String] {
        let text = hide ? SnowSettings.shared.fltrHideList : SnowSettings.shared.fltrMarkList
        return text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    public static func setLines(_ lines: [String], hide: Bool) {
        var out: [String] = []
        var seen = Set<String>()
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || !seen.insert(line.lowercased()).inserted { continue }
            out.append(line)
        }
        let text = out.joined(separator: "\n")
        if hide {
            SnowSettings.shared.fltrHideList = text
        } else {
            SnowSettings.shared.fltrMarkList = text
        }
    }
}
