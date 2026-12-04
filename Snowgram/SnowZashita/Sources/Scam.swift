/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation

public enum Scam {
    public static let none = 0
    public static let share = 1
    public static let login = 2
    public static let logger = 3
    public static let phish = 4
    public static let claim = 5
    public static let fakeBot = 6

    private static let maxTargets = 80
    private static let maxHosts = 300
    private static let maxText = 20000
    private static let decodePasses = 3

    private static let shareDeep = try! NSRegularExpression(pattern: "(?<![a-z0-9])tg:/{0,2}(?:msg|share)(?![a-z0-9])", options: [])
    private static let shareWeb = try! NSRegularExpression(pattern: "(?<![a-z0-9.-])(?:t\\.me|telegram\\.me|telegram\\.dog|tg\\.dev)/(?:share(?:/url)?|msg(?:_url)?)(?![a-z0-9_])", options: [])
    private static let loginDeep = try! NSRegularExpression(pattern: "(?<![a-z0-9])tg:/{0,2}login(?![a-z0-9])", options: [])
    private static let loginWeb = try! NSRegularExpression(pattern: "(?<![a-z0-9.-])(?:t\\.me|telegram\\.me|telegram\\.dog|tg\\.dev)/login(?![a-z0-9_])", options: [])
    private static let hostPattern = try! NSRegularExpression(pattern: "[\\p{L}\\p{N}][\\p{L}\\p{N}-]*(?:\\.[\\p{L}\\p{N}][\\p{L}\\p{N}-]*)+", options: [])
    private static let botLink = try! NSRegularExpression(pattern: "(?<![a-z0-9.-])(?:t\\.me|telegram\\.me|telegram\\.dog)/(?:s/)?@?([a-z0-9_]{4,32})", options: [])
    private static let botDeep = try! NSRegularExpression(pattern: "(?<![a-z0-9])tg:/{0,2}resolve\\?domain=([a-z0-9_]{4,32})", options: [])

    // iplogger domeny
    private static let loggerDomains: [String] = [
        "2no.co", "yip.su", "blasze.tk", "blasze.com", "leancoding.co", "stopify.co", "freegiftcards.co",
        "joinmy.site", "curiouscat.club", "catsnthings.fun", "catsnthings.com", "spottyfly.com", "quickmessage.us",
        "bmwforum.co", "lovebird.guru", "ps3cfw.com", "gamingfun.me", "iplis.ru", "ezstat.ru", "grabify.icu",
        "ipgrabber.ru", "ipgraber.ru", "whatstheirip.com"
    ]

    private static let loggerParts: [String] = ["iplogger", "grabify", "ipgrab", "ip-logger", "blasze", "whatstheirip"]

    private static let officialHosts: [String] = [
        "telegram.org", "t.me", "telegram.me", "telegra.ph", "telegram.dog", "tg.dev", "telesco.pe", "fragment.com",
        "ton.org", "tonkeeper.com", "tonhub.com", "mytonwallet.io", "wallet.tg", "ton.app", "getgems.io"
    ]

    private static let trustedHosts: [String] = [
        "telegram.com", "telegram.hr", "python-telegram-bot.org", "github.com", "github.io", "readthedocs.io",
        "npmjs.com", "pypi.org", "wikipedia.org", "youtube.com", "youtu.be", "google.com", "apple.com", "habr.com",
        "vk.com", "ok.ru", "4pda.to", "tgstat.ru", "tlgrm.ru", "telemetr.io", "archive.org"
    ]

    private static let phishTlds: Set<String> = [
        "com", "net", "org", "ru", "io", "me", "xyz", "top", "site", "online", "info", "co", "cc", "tk", "ml", "ga",
        "cf", "gq", "club", "vip", "link", "live", "shop", "store", "pro", "ws", "su", "pw", "cn", "click", "icu",
        "fun", "life", "world", "website", "tech", "space", "cloud", "digital", "page", "one", "in", "ua", "by",
        "kz", "uz", "biz", "us", "eu", "pe", "ph", "tg", "wiki", "so", "to", "gift", "gifts", "wtf", "bar", "cfd",
        "sbs", "lol", "buzz", "quest", "today", "pics", "cyou", "bond", "lat", "best", "de", "uk", "fr", "it", "nl",
        "pl", "tr", "ir", "id", "br", "vn", "ae", "work", "support", "help", "cam", "rest", "monster", "party",
        "games", "ltd", "agency", "network", "cash", "money", "finance", "claims", "sh", "gl", "ly", "gg", "tv",
        "cx", "sx", "la", "ac", "im", "ink", "pm", "example", "test", "invalid"
    ]

    // opechatki tozhe
    private static let strongBrands: [String] = [
        "telegram", "telgram", "telegam", "telegran", "teleqram", "tlegram", "tonkeeper", "tonkeepr", "tonkeper",
        "tonkepper", "mytonwallet", "mytonwalet", "tonhub", "fragmnet", "fragmet", "framgent", "fragmnt"
    ]

    private static let strongFolded: [String] = Scam.strongBrands.map { Scam.fold($0, aggressive: true) }

    private static let brandPhrases: [String] = ["wallet-ton", "ton-wallet", "tg-wallet", "wallet-tg"]
    private static let brandLabels: Set<String> = ["tonwallet", "walletton", "tgwallet", "wallettg"]

    private static let weakBrands: Set<String> = ["fragment", "tgram", "tg", "ton", "toncoin"]

    private static let claimWords: Set<String> = [
        "gift", "gifts", "nft", "nfts", "premium", "claim", "airdrop", "drop", "giveaway", "bonus", "reward",
        "rewards", "stars", "username", "usernames", "auction", "free", "promo"
    ]
    private static let claimStems: [String] = [
        "premium", "gift", "nft", "claim", "airdrop", "giveaway", "bonus", "reward", "stars", "username", "auction",
        "free", "promo"
    ]
    private static let loginWords: Set<String> = ["login", "signin", "verify", "verification", "auth", "confirm", "qr"]
    private static let loginStems: [String] = ["login", "signin", "verif", "auth", "confirm", "qrcode"]
    private static let fusedLogin: [String] = ["tglogin", "tgverify", "tgauth", "tgconfirm", "tgsignin", "tgcode"]
    private static let fusedClaim: [String] = [
        "tggift", "tgnft", "tgpremium", "tgairdrop", "tgclaim", "tgdrop", "tgstars", "tongift", "tonnft",
        "tonairdrop", "tonclaim", "tondrop", "tonpremium"
    ]

    private static let editTargets: [[UInt8]] = Scam.officialHosts.filter { $0.utf8.count >= 10 }.map { Array($0.utf8) }

    // nastoyashie boty
    private static let officialUsers: Set<String> = [
        "premiumbot", "wallet", "botfather", "gif", "stickers", "telegram", "spambot", "gdprbot", "telegrambots",
        "telegramtips", "telegramapps"
    ]
    private static let botBrandWords: [String] = [
        "premium", "gift", "support", "official", "verify", "security", "wallet", "nft", "stars", "admin", "airdrop", "claim"
    ]

    private static let confusables: [Unicode.Scalar: Unicode.Scalar] = [
        "\u{0430}": "a", "\u{0432}": "b", "\u{0435}": "e", "\u{043A}": "k", "\u{043C}": "m", "\u{043D}": "h",
        "\u{043E}": "o", "\u{0440}": "p", "\u{0441}": "c", "\u{0442}": "t", "\u{0443}": "y", "\u{0445}": "x",
        "\u{0456}": "i", "\u{0458}": "j", "\u{0455}": "s", "\u{0501}": "d", "\u{04CF}": "l", "\u{04BB}": "h",
        "\u{051B}": "q", "\u{051D}": "w", "\u{0475}": "v", "\u{0261}": "g", "\u{0131}": "i", "\u{0142}": "l",
        "\u{03B1}": "a", "\u{03BF}": "o", "\u{03BD}": "v", "\u{03C1}": "p", "\u{03C4}": "t", "\u{03B5}": "e",
        "\u{03B9}": "i", "\u{03BA}": "k", "\u{03C5}": "u", "\u{03C7}": "x", "\u{0251}": "a", "\u{0269}": "i"
    ]

    private static func isIgnorable(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .format, .control:
            return true
        default:
            break
        }
        let v = scalar.value
        if v == 0x034F || v == 0x115F || v == 0x1160 || v == 0x3164 || v == 0xFFA0 || v == 0x2800 {
            return true
        }
        return (v >= 0xFE00 && v <= 0xFE0F) || (v >= 0xE0100 && v <= 0xE01EF)
    }

    private static func stripIgnorable(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if scalar == "\n" || scalar == "\r" || scalar == "\t" {
                out.append(" ")
            } else if !self.isIgnorable(scalar) {
                out.append(scalar)
            }
        }
        return String(out)
    }

    private static func hexValue(_ byte: UInt8) -> Int {
        if byte >= 0x30 && byte <= 0x39 {
            return Int(byte) - 0x30
        }
        if byte >= 0x61 && byte <= 0x66 {
            return Int(byte) - 0x61 + 10
        }
        if byte >= 0x41 && byte <= 0x46 {
            return Int(byte) - 0x41 + 10
        }
        return -1
    }

    private static func isEscape(_ input: [UInt8], _ i: Int) -> Bool {
        return i + 2 < input.count && input[i] == 0x25 && self.hexValue(input[i + 1]) >= 0 && self.hexValue(input[i + 2]) >= 0
    }

    private static func percentDecode(_ text: String) -> String {
        if !text.contains("%") {
            return text
        }
        let input = Array(text.utf8)
        var output: [UInt8] = []
        output.reserveCapacity(input.count)
        var i = 0
        while i < input.count {
            if self.isEscape(input, i) {
                var bytes: [UInt8] = []
                while self.isEscape(input, i) {
                    bytes.append(UInt8(self.hexValue(input[i + 1]) * 16 + self.hexValue(input[i + 2])))
                    i += 3
                }
                output.append(contentsOf: Array(String(decoding: bytes, as: UTF8.self).utf8))
            } else {
                output.append(input[i])
                i += 1
            }
        }
        return String(decoding: output, as: UTF8.self)
    }

    public static func normalize(_ input: String) -> String {
        if input.isEmpty {
            return ""
        }
        var s = input
        if s.utf16.count > self.maxText {
            s = String(decoding: Array(s.utf16.prefix(self.maxText)), as: UTF16.self)
        }
        s = s.precomposedStringWithCompatibilityMapping
        s = self.stripIgnorable(s).lowercased()
        for _ in 0 ..< self.decodePasses {
            let decoded = self.percentDecode(s)
            if decoded == s {
                break
            }
            s = self.stripIgnorable(decoded.precomposedStringWithCompatibilityMapping).lowercased()
        }
        return s
    }

    private static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.firstMatch(in: text, options: [], range: range) != nil
    }

    private static func hostIn(_ host: String, _ list: [String]) -> Bool {
        for domain in list {
            if host == domain || host.hasSuffix("." + domain) {
                return true
            }
        }
        return false
    }

    private static func isLoggerHost(_ host: String) -> Bool {
        if self.hostIn(host, self.loggerDomains) {
            return true
        }
        for part in self.loggerParts {
            if host.contains(part) {
                return true
            }
        }
        return false
    }

    private static func fold(_ text: String, aggressive: Bool) -> String {
        var out = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            var mapped = self.confusables[scalar] ?? scalar
            if aggressive {
                if mapped == "i" || mapped == "1" {
                    mapped = "l"
                } else if mapped == "0" {
                    mapped = "o"
                }
            }
            out.append(mapped)
        }
        var result = String(out)
        if aggressive {
            result = result.replacingOccurrences(of: "rn", with: "m").replacingOccurrences(of: "vv", with: "w")
        }
        return result
    }

    private static func punycodeAdapt(_ delta: Int, _ points: Int, _ first: Bool) -> Int {
        var d = first ? delta / 700 : delta / 2
        d += d / points
        var k = 0
        while d > 455 {
            d /= 35
            k += 36
        }
        return k + (36 * d) / (d + 38)
    }

    private static func punycodeDecode(_ label: String) -> String? {
        let bytes = Array(label.utf8)
        if bytes.isEmpty || bytes.count > 63 {
            return nil
        }
        var output: [UInt32] = []
        var index = 0
        if let delimiter = bytes.lastIndex(of: 0x2D) {
            for k in 0 ..< delimiter {
                if bytes[k] >= 0x80 {
                    return nil
                }
                output.append(UInt32(bytes[k]))
            }
            index = delimiter + 1
        }
        var n = 128
        var i = 0
        var bias = 72
        while index < bytes.count {
            let oldI = i
            var w = 1
            var k = 36
            while true {
                if index >= bytes.count {
                    return nil
                }
                let c = Int(bytes[index])
                index += 1
                let digit: Int
                if c >= 0x30 && c <= 0x39 {
                    digit = c - 22
                } else if c >= 0x61 && c <= 0x7A {
                    digit = c - 0x61
                } else {
                    return nil
                }
                i += digit * w
                let t = k <= bias ? 1 : (k >= bias + 26 ? 26 : k - bias)
                if digit < t {
                    break
                }
                w *= 36 - t
                if w > 0x1000000 {
                    return nil
                }
                k += 36
            }
            let count = output.count + 1
            bias = self.punycodeAdapt(i - oldI, count, oldI == 0)
            n += i / count
            i %= count
            if n > 0x10FFFF {
                return nil
            }
            output.insert(UInt32(n), at: i)
            i += 1
        }
        var view = String.UnicodeScalarView()
        for value in output {
            guard let scalar = Unicode.Scalar(value) else {
                return nil
            }
            view.append(scalar)
        }
        return String(view).lowercased()
    }

    private static func editDistance(_ a: [UInt8], _ b: [UInt8], limit: Int) -> Int {
        let n = a.count
        let m = b.count
        if n == 0 || m == 0 || abs(n - m) > limit {
            return limit + 1
        }
        var d = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
        for i in 0 ... n {
            d[i][0] = i
        }
        for j in 0 ... m {
            d[0][j] = j
        }
        for i in 1 ... n {
            for j in 1 ... m {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                var best = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost)
                if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] {
                    best = min(best, d[i - 2][j - 2] + 1)
                }
                d[i][j] = best
            }
        }
        return d[n][m]
    }

    private static func phishKind(_ host: String) -> Int {
        if self.hostIn(host, self.officialHosts) || self.hostIn(host, self.trustedHosts) {
            return self.none
        }
        let labels = host.split(separator: ".").map { String($0) }
        guard labels.count >= 2, let tld = labels.last else {
            return self.none
        }
        if !self.phishTlds.contains(tld) && !tld.hasPrefix("xn--") {
            return self.none
        }
        var strong = false
        var weak = false
        var loginPart = false
        var loginStem = false
        var claimPart = false
        var claimStem = false
        var fusedLoginHit = false
        var fusedClaimHit = false
        for label in labels.dropLast() {
            var text = label
            if label.hasPrefix("xn--"), let decoded = self.punycodeDecode(String(label.dropFirst(4))) {
                text = decoded
            }
            let plain = self.fold(text, aggressive: false)
            let compactPlain = plain.replacingOccurrences(of: "-", with: "")
            let compactFold = self.fold(text, aggressive: true).replacingOccurrences(of: "-", with: "")
            let parts = plain.split(separator: "-").map { String($0) }
            if self.strongFolded.contains(where: { compactFold.contains($0) })
                || self.brandPhrases.contains(where: { plain.contains($0) })
                || self.brandLabels.contains(compactPlain) {
                strong = true
            }
            if parts.contains(where: { self.weakBrands.contains($0) }) {
                weak = true
            }
            if parts.contains(where: { self.loginWords.contains($0) }) {
                loginPart = true
            }
            if self.loginStems.contains(where: { compactPlain.contains($0) }) {
                loginStem = true
            }
            if parts.contains(where: { self.claimWords.contains($0) }) {
                claimPart = true
            }
            if self.claimStems.contains(where: { compactPlain.contains($0) }) {
                claimStem = true
            }
            if self.fusedLogin.contains(where: { compactPlain.contains($0) }) {
                fusedLoginHit = true
            }
            if self.fusedClaim.contains(where: { compactPlain.contains($0) }) {
                fusedClaimHit = true
            }
        }
        if strong {
            if loginPart || loginStem {
                return self.login
            }
            if claimPart || claimStem {
                return self.claim
            }
            return self.phish
        }
        if weak {
            if claimPart {
                return self.claim
            }
            if loginPart {
                return self.login
            }
        }
        if fusedLoginHit {
            return self.login
        }
        if fusedClaimHit {
            return self.claim
        }
        let registrable = Array((labels[labels.count - 2] + "." + tld).utf8)
        if registrable.count <= 40 {
            for target in self.editTargets {
                let limit = target.count >= 13 ? 2 : 1
                if self.editDistance(registrable, target, limit: limit) <= limit {
                    return self.phish
                }
            }
        }
        return self.none
    }

    private static func isImpersonatedBot(_ username: String) -> Bool {
        let name = username.replacingOccurrences(of: "_", with: "")
        if self.officialUsers.contains(name) {
            return false
        }
        if name.contains("botfather") {
            return true
        }
        let hasBot = name.contains("bot")
        if name.contains("telegram") || name.contains("tonkeeper") {
            return hasBot || self.botBrandWords.contains(where: { name.contains($0) })
        }
        if hasBot && (name.contains("premium") || name.contains("fragment")) {
            return true
        }
        if hasBot && name.contains("official") {
            return ["gift", "telegram", "wallet", "stars", "premium", "fragment"].contains(where: { name.contains($0) })
        }
        return false
    }

    private static func botKind(_ text: String) -> Int {
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        var checked = 0
        for regex in [self.botLink, self.botDeep] {
            for match in regex.matches(in: text, options: [], range: range) {
                checked += 1
                if checked > self.maxTargets {
                    return self.none
                }
                if self.isImpersonatedBot(ns.substring(with: match.range(at: 1))) {
                    return self.fakeBot
                }
            }
        }
        return self.none
    }

    private static func kindOfNormalized(_ text: String) -> Int {
        if text.isEmpty {
            return self.none
        }
        if self.matches(self.shareDeep, text) || self.matches(self.shareWeb, text) {
            var rest = text
            var shareCount = 0
            for regex in [self.shareDeep, self.shareWeb] {
                let range = NSRange(location: 0, length: (rest as NSString).length)
                shareCount += regex.numberOfMatches(in: rest, options: [], range: range)
                rest = regex.stringByReplacingMatches(in: rest, options: [], range: range, withTemplate: " ")
            }
            if shareCount > 1 {
                return self.share
            }
            return self.kindOfNormalized(rest) != self.none ? self.share : self.none
        }
        if self.matches(self.loginDeep, text) || self.matches(self.loginWeb, text) {
            return self.login
        }
        let ns = text as NSString
        let found = self.hostPattern.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
        var checked = 0
        for match in found {
            checked += 1
            if checked > self.maxHosts {
                break
            }
            let host = ns.substring(with: match.range)
            if self.isLoggerHost(host) {
                return self.logger
            }
            let phishing = self.phishKind(host)
            if phishing != self.none {
                return phishing
            }
            let end = match.range.location + match.range.length
            if end + 1 < ns.length && ns.character(at: end) == 0x40 && self.hostIn(host, self.officialHosts) {
                let next = ns.character(at: end + 1)
                if (next >= 0x61 && next <= 0x7A) || (next >= 0x30 && next <= 0x39) {
                    return self.phish
                }
            }
        }
        return self.botKind(text)
    }

    public static func kind(_ text: String, targets: [String]) -> Int {
        var found = self.kindOfNormalized(self.normalize(text))
        if found != self.none {
            return found
        }
        var count = 0
        for target in targets {
            if target.isEmpty {
                continue
            }
            found = self.kindOfNormalized(self.normalize(target))
            if found != self.none {
                return found
            }
            count += 1
            if count >= self.maxTargets {
                break
            }
        }
        return self.none
    }

    public static func hits(_ text: String, targets: [String]) -> Bool {
        return self.kind(text, targets: targets) != self.none
    }
}
