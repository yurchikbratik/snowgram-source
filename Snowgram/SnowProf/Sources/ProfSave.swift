import Foundation

public enum ProfImena {
    static let maxName = 120
    private static let maxExt = 12
    private static let forbidden: Set<Character> = ["\\", "/", ":", "*", "?", "\"", "<", ">", "|"]

    public static func sanitize(_ name: String?) -> String {
        guard let name else { return "" }
        var out = String.UnicodeScalarView()
        for s in name.unicodeScalars {
            let v = s.value
            if v < 0x20 || v == 0x7f || v == 0x202E { continue }
            if v < 0x80 && forbidden.contains(Character(s)) { continue }
            out.append(s)
        }
        var t = String(out).trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasPrefix(".") {
            t = String(t.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        while t.hasSuffix(".") || t.hasSuffix(" ") {
            t = String(t.dropLast())
        }
        if t.count > maxName {
            if let dot = t.lastIndex(of: "."), dot != t.startIndex, t.distance(from: dot, to: t.endIndex) <= maxExt + 1 {
                let ext = String(t[dot...])
                t = String(String(t[t.startIndex ..< dot]).prefix(maxName - ext.count)) + ext
            } else {
                t = String(t.prefix(maxName))
            }
        }
        return t
    }

    public static func ext(mime: String?) -> String {
        switch (mime ?? "").trimmingCharacters(in: .whitespaces).lowercased() {
        case "image/jpeg": return "jpg"
        case "image/png": return "png"
        case "image/webp": return "webp"
        case "image/gif": return "gif"
        case "image/heic": return "heic"
        case "video/mp4": return "mp4"
        case "video/quicktime": return "mov"
        case "video/x-matroska": return "mkv"
        case "video/webm": return "webm"
        case "audio/mpeg": return "mp3"
        case "audio/mp4", "audio/m4a", "audio/x-m4a": return "m4a"
        case "audio/ogg": return "ogg"
        case "audio/opus": return "opus"
        case "audio/wav", "audio/x-wav": return "wav"
        case "audio/flac": return "flac"
        case "application/pdf": return "pdf"
        case "application/zip": return "zip"
        case "text/plain": return "txt"
        default: return ""
        }
    }

    public static func ext(of name: String?) -> String {
        guard let name, let dot = name.lastIndex(of: ".") else { return "" }
        let e = String(name[name.index(after: dot)...]).lowercased()
        if e.isEmpty || e.count > maxExt { return "" }
        for s in e.unicodeScalars where !((s.value >= 97 && s.value <= 122) || (s.value >= 48 && s.value <= 57)) {
            return ""
        }
        return e
    }

    private static func stamp(_ seconds: Int64) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyyMMdd_HHmmss"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(seconds)))
    }

    public static func photo(date: Int64, id: Int32) -> String {
        "IMG_\(stamp(date))_\(id).jpg"
    }

    public static func video(date: Int64, id: Int32, ext: String) -> String {
        let e = !ext.isEmpty && ext.count <= 5 ? ext.lowercased() : "mp4"
        return "VID_\(stamp(date))_\(id).\(e)"
    }

    public static func voice(date: Int64, id: Int32, mime: String?) -> String {
        let e = self.ext(mime: mime)
        return "voice_\(stamp(date))_\(id).\(e.isEmpty ? "ogg" : e)"
    }

    public static func document(_ original: String?, id: Int32, mime: String?, audio: Bool) -> String {
        let clean = sanitize(original)
        let known = ext(mime: mime)
        if !clean.isEmpty {
            if ext(of: clean).isEmpty && !known.isEmpty {
                return String(clean.prefix(maxName - known.count - 1)) + "." + known
            }
            return clean
        }
        return (audio ? "audio_" : "file_") + String(id) + (known.isEmpty ? "" : "." + known)
    }

    public static func isMusic(_ music: Bool, mime: String?) -> Bool {
        music && (mime ?? "").trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("audio/")
    }
}

public final class ProfOkno {
    private enum State {
        case queued, active, finished
    }

    private let total: Int
    private let width: Int
    private let attempts: Int
    private let stall: Double
    private let retryDelay: Double
    private var state: [State]
    private var tries: [Int]
    private var seen: [Double]
    private var notBefore: [Double]
    private var retries: [Int] = []
    private var next = 0
    private var activeCount = 0
    public private(set) var finished = 0
    public private(set) var succeeded = 0
    public private(set) var failed = 0

    public init(total: Int, width: Int, attempts: Int, stall: Double, retryDelay: Double) {
        self.total = max(0, total)
        self.width = max(1, width)
        self.attempts = max(1, attempts)
        self.stall = stall
        self.retryDelay = retryDelay
        state = Array(repeating: .queued, count: self.total)
        tries = Array(repeating: 0, count: self.total)
        seen = Array(repeating: 0, count: self.total)
        notBefore = Array(repeating: 0, count: self.total)
    }

    public var totalCount: Int { total }

    public var idle: Bool {
        activeCount == 0 && retries.isEmpty && next >= total
    }

    public func startable(now: Double) -> [Int] {
        var out: [Int] = []
        while activeCount < width {
            let i: Int
            if let r = retries.first, notBefore[r] <= now {
                retries.removeFirst()
                i = r
            } else if next < total {
                i = next
                next += 1
            } else {
                break
            }
            state[i] = .active
            seen[i] = now
            activeCount += 1
            out.append(i)
        }
        return out
    }

    public func alive(_ i: Int, now: Double) {
        if i >= 0 && i < total && state[i] == .active {
            seen[i] = now
        }
    }

    public func ended(_ i: Int, ok: Bool, retryable: Bool, now: Double) {
        if i < 0 || i >= total || state[i] != .active { return }
        activeCount -= 1
        if ok {
            state[i] = .finished
            finished += 1
            succeeded += 1
            return
        }
        tries[i] += 1
        if retryable && tries[i] < attempts {
            state[i] = .queued
            notBefore[i] = now + retryDelay
            retries.append(i)
            return
        }
        state[i] = .finished
        finished += 1
        failed += 1
    }

    public func stalled(now: Double) -> [Int] {
        if activeCount == 0 { return [] }
        return (0 ..< total).filter { state[$0] == .active && now - seen[$0] >= stall }
    }

    public func abort() {
        for i in 0 ..< total where state[i] != .finished {
            state[i] = .finished
            finished += 1
        }
        activeCount = 0
        retries.removeAll()
        next = total
    }
}
