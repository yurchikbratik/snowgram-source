/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import AppBundle
import SnowStorage

public enum SnowLang {
    private static let file = JSONFile<[String: String]>(name: "lang.json", fallback: [:])
    private static let lock = NSLock()
    private static var bundles: [String: Bundle] = [:]

    public static let yazyki: [(code: String, name: String, flag: String)] = [
        ("en", "English", "\u{1F1EC}\u{1F1E7}"), ("ru", "Русский", "\u{1F1F7}\u{1F1FA}"), ("uk", "Українська", "\u{1F1FA}\u{1F1E6}"),
        ("be", "Беларуская", "\u{1F1E7}\u{1F1FE}"), ("kk", "Қазақша", "\u{1F1F0}\u{1F1FF}"), ("uz", "O'zbekcha", "\u{1F1FA}\u{1F1FF}"),
        ("az", "Azərbaycanca", "\u{1F1E6}\u{1F1FF}"), ("hy", "Հայերեն", "\u{1F1E6}\u{1F1F2}"), ("ka", "ქართული", "\u{1F1EC}\u{1F1EA}"),
        ("ky", "Кыргызча", "\u{1F1F0}\u{1F1EC}"), ("tg", "Тоҷикӣ", "\u{1F1F9}\u{1F1EF}"), ("tk", "Türkmençe", "\u{1F1F9}\u{1F1F2}"),
        ("ro", "Română", "\u{1F1F2}\u{1F1E9}"), ("de", "Deutsch", "\u{1F1E9}\u{1F1EA}"), ("es", "Español", "\u{1F1EA}\u{1F1F8}"),
        ("fr", "Français", "\u{1F1EB}\u{1F1F7}"), ("it", "Italiano", "\u{1F1EE}\u{1F1F9}"), ("pt", "Português", "\u{1F1E7}\u{1F1F7}"),
        ("pl", "Polski", "\u{1F1F5}\u{1F1F1}"), ("tr", "Türkçe", "\u{1F1F9}\u{1F1F7}"), ("ar", "العربية", "\u{1F1F8}\u{1F1E6}"),
        ("fa", "فارسی", "\u{1F1EE}\u{1F1F7}"), ("he", "עברית", "\u{1F1EE}\u{1F1F1}"), ("zh", "中文", "\u{1F1E8}\u{1F1F3}"),
        ("ja", "日本語", "\u{1F1EF}\u{1F1F5}")
    ]

    static let known = Set(yazyki.map { $0.code })

    public static var mode: String {
        get {
            return file.value["mode"] ?? "auto"
        }
        set { file.update { $0["mode"] = newValue } }
    }

    public static var auto: String {
        get { file.value["auto"] ?? Locale.preferredLanguages.first ?? "en" }
        set {
            if file.value["auto"] != newValue { file.update { $0["auto"] = newValue } }
        }
    }

    public static var code: String {
        let m = mode
        return supported(m == "auto" ? auto : m)
    }

    public static func supported(_ tag: String) -> String {
        var c = tag.lowercased().replacingOccurrences(of: "_", with: "-")
        if let i = c.firstIndex(of: "-") { c = String(c[..<i]) }
        if c == "mo" { c = "ro" }
        if c == "iw" { c = "he" }
        return known.contains(c) ? c : "en"
    }

    static func text(_ key: String) -> String {
        text(key, in: code)
    }

    public static func text(_ key: String, in c: String) -> String {
        let chain = c == "uk" ? ["uk", "ru", "en"] : (c == "en" ? ["en"] : [c, "en"])
        for l in chain {
            if let b = bundle(l) {
                let s = b.localizedString(forKey: key, value: nil, table: "Snowgram")
                if s != key { return s }
            }
        }
        return key
    }

    private static func bundle(_ code: String) -> Bundle? {
        lock.lock()
        defer { lock.unlock() }
        if let b = bundles[code] { return b }
        guard let p = getAppBundle().path(forResource: code, ofType: "lproj"), let b = Bundle(path: p) else { return nil }
        bundles[code] = b
        return b
    }
}

public func L(_ key: String) -> String {
    SnowLang.text(key)
}

public func L(_ key: String, _ args: Any...) -> String {
    String(format: SnowLang.text(key), arguments: args.map { NSString(string: String(describing: $0)) })
}
