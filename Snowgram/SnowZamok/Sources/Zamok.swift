/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import Security
import CommonCrypto
import SnowStorage
import SnowSettings

public enum ZamokCheck {
    case right
    case wrong
    case wait(Int)
}

public final class Zamok {
    public static let shared = Zamok()

    public static let relockOptions: [Int] = [0, 60, 300, 900, -1]

    private static let idsKey = "sgl.ids"
    private static let codeKey = "sgl.code"
    private static let wrongKey = "sgl.wrong"
    private static let untilKey = "sgl.until"
    private static let levelKey = "sgl.level"
    private static let service = "snowgram.chatlock"
    private static let rounds = 60000
    private static let maxWrong = 5
    private static let waits: [Double] = [30, 60, 300, 900, 3600]

    private let lock = NSLock()
    private let defaults = UserDefaults(suiteName: SnowPaths.appGroup) ?? .standard
    private var locked: Set<Int64>
    private var unlocked = Set<Int64>()
    private var bgSince: Double = 0
    private var bumps = 0
    private var observers: [Int: () -> Void] = [:]
    private var lastId = 0
    private var codeLoaded = false
    private var codeRecord: String?
    private var wrong = 0
    private var blockedUntil: Double = 0
    private var level = 0

    private init() {
        locked = Zamok.parse(defaults.string(forKey: Zamok.idsKey))
        wrong = defaults.integer(forKey: Zamok.wrongKey)
        blockedUntil = defaults.double(forKey: Zamok.untilKey)
        level = defaults.integer(forKey: Zamok.levelKey)
    }

    private static func parse(_ text: String?) -> Set<Int64> {
        Set((text ?? "").split(separator: ",").compactMap { Int64($0) })
    }

    public static func stored(peer: String?) -> Bool {
        guard let peer, let id = Int64(peer) else { return false }
        let defaults = UserDefaults(suiteName: SnowPaths.appGroup) ?? .standard
        return parse(defaults.string(forKey: idsKey)).contains(id)
    }

    public var epoch: Int {
        lock.lock()
        defer { lock.unlock() }
        return bumps
    }

    public func isLocked(_ peer: Int64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return locked.contains(peer)
    }

    public func needsUnlock(_ peer: Int64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return locked.contains(peer) && !unlocked.contains(peer)
    }

    public var hasAny: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !locked.isEmpty
    }

    public func lockedIds() -> [Int64] {
        lock.lock()
        defer { lock.unlock() }
        return locked.sorted()
    }

    public func setLocked(_ peer: Int64, _ on: Bool) {
        lock.lock()
        let changed = on ? locked.insert(peer).inserted : locked.remove(peer) != nil
        unlocked.remove(peer)
        let text = locked.map { String($0) }.sorted().joined(separator: ",")
        lock.unlock()
        if changed { defaults.set(text, forKey: Zamok.idsKey) }
        notify()
    }

    public func markUnlocked(_ peer: Int64) {
        lock.lock()
        let added = unlocked.insert(peer).inserted
        lock.unlock()
        if added { notify() }
    }

    public func relockAll() {
        lock.lock()
        let had = !unlocked.isEmpty
        unlocked.removeAll()
        lock.unlock()
        if had { notify() }
    }

    public func didEnterBackground() {
        lock.lock()
        bgSince = Date().timeIntervalSince1970
        lock.unlock()
    }

    public func willEnterForeground() {
        let seconds = SnowSettings.shared.zamokRelock
        lock.lock()
        let since = bgSince
        bgSince = 0
        lock.unlock()
        if seconds < 0 || since <= 0 { return }
        if Date().timeIntervalSince1970 - since >= Double(seconds) { relockAll() }
    }

    @discardableResult
    public func observe(_ handler: @escaping () -> Void) -> Int {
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

    private func notify() {
        lock.lock()
        bumps += 1
        let calls = Array(observers.values)
        lock.unlock()
        calls.forEach { $0() }
    }

    private func record() -> String? {
        lock.lock()
        if codeLoaded {
            defer { lock.unlock() }
            return codeRecord
        }
        lock.unlock()
        let read = Zamok.keychainRead()
        var value = read.value
        var sure = read.sure
        if value == nil, let spare = defaults.string(forKey: Zamok.codeKey) {
            value = spare
            sure = true
        }
        if sure {
            lock.lock()
            codeRecord = value
            codeLoaded = true
            lock.unlock()
        }
        return value
    }

    public var hasCode: Bool {
        record() != nil
    }

    public var codeIsNumeric: Bool {
        guard let record = record() else { return true }
        let parts = record.split(separator: ";")
        return parts.count < 2 || parts[1] != "a"
    }

    public func setCode(_ code: String, numeric: Bool) {
        var salt = [UInt8](repeating: 0, count: 16)
        if SecRandomCopyBytes(kSecRandomDefault, salt.count, &salt) != errSecSuccess {
            salt = salt.map { _ in UInt8.random(in: 0...255) }
        }
        guard let hash = Zamok.derive(code, salt: salt) else { return }
        let text = "1;" + (numeric ? "n" : "a") + ";" + Zamok.hex(salt) + ";" + Zamok.hex(hash)
        if Zamok.keychainWrite(text) {
            defaults.removeObject(forKey: Zamok.codeKey)
        } else {
            defaults.set(text, forKey: Zamok.codeKey)
        }
        lock.lock()
        codeRecord = text
        codeLoaded = true
        wrong = 0
        blockedUntil = 0
        level = 0
        saveTries()
        lock.unlock()
    }

    public func clearCode() {
        Zamok.keychainWrite(nil)
        defaults.removeObject(forKey: Zamok.codeKey)
        lock.lock()
        codeRecord = nil
        codeLoaded = true
        lock.unlock()
    }

    private func saveTries() {
        defaults.set(wrong, forKey: Zamok.wrongKey)
        defaults.set(blockedUntil, forKey: Zamok.untilKey)
        defaults.set(level, forKey: Zamok.levelKey)
    }

    public func secondsToWait() -> Int {
        lock.lock()
        defer { lock.unlock() }
        let now = Date().timeIntervalSince1970
        let longest = Zamok.waits[Zamok.waits.count - 1]
        // esli chasy pereveli
        if blockedUntil - now > longest {
            blockedUntil = now + longest
            saveTries()
        }
        let left = blockedUntil - now
        return left > 0 ? Int(left.rounded(.up)) : 0
    }

    public func check(_ code: String) -> ZamokCheck {
        let wait = secondsToWait()
        if wait > 0 { return .wait(wait) }
        guard let record = record() else { return .wrong }
        let parts = record.split(separator: ";").map(String.init)
        var right = false
        if parts.count == 4, let salt = Zamok.unhex(parts[2]), let stored = Zamok.unhex(parts[3]), let hash = Zamok.derive(code, salt: salt), hash.count == stored.count {
            var diff: UInt8 = 0
            // bez rannego vyhoda
            for i in 0..<hash.count { diff |= hash[i] ^ stored[i] }
            right = diff == 0
        }
        lock.lock()
        defer { lock.unlock() }
        defer { saveTries() }
        if right {
            wrong = 0
            blockedUntil = 0
            level = 0
            return .right
        }
        wrong += 1
        if wrong >= Zamok.maxWrong || level > 0 {
            let seconds = Zamok.waits[min(level, Zamok.waits.count - 1)]
            level += 1
            wrong = 0
            blockedUntil = Date().timeIntervalSince1970 + seconds
            return .wait(Int(seconds))
        }
        return .wrong
    }

    private static func derive(_ code: String, salt: [UInt8]) -> [UInt8]? {
        let password = Array(code.utf8).map { Int8(bitPattern: $0) }
        var out = [UInt8](repeating: 0, count: 32)
        let status = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, password.count, salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512), UInt32(rounds), &out, out.count)
        return status == Int32(kCCSuccess) ? out : nil
    }

    private static func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }

    private static func unhex(_ text: String) -> [UInt8]? {
        let chars = Array(text.utf8)
        if chars.count % 2 != 0 { return nil }
        var out: [UInt8] = []
        var i = 0
        while i < chars.count {
            guard let high = nibble(chars[i]), let low = nibble(chars[i + 1]) else { return nil }
            out.append(high << 4 | low)
            i += 2
        }
        return out
    }

    private static func nibble(_ c: UInt8) -> UInt8? {
        switch c {
        case 48...57: return c - 48
        case 97...102: return c - 87
        case 65...70: return c - 55
        default: return nil
        }
    }

    private static func query() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "code"]
    }

    private static func keychainRead() -> (value: String?, sure: Bool) {
        var q = query()
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data {
            return (String(data: data, encoding: .utf8), true)
        }
        return (nil, status == errSecItemNotFound)
    }

    @discardableResult
    private static func keychainWrite(_ value: String?) -> Bool {
        let q = query()
        SecItemDelete(q as CFDictionary)
        guard let value else { return true }
        var add = q
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
}
