import Foundation
import SnowStorage

public enum SkrMute {
    private static let name = "muted_accounts.txt"
    private static let oldKey = "sgn.muted"
    private static let lock = NSLock()
    private static var observers: [Int: () -> Void] = [:]
    private static var lastId = 0

    private static func parse(_ text: String) -> Set<Int64> {
        Set(text.split(separator: ",").compactMap { Int64($0) })
    }

    private static func write(_ ids: Set<Int64>) -> Bool {
        let text = ids.map { String($0) }.sorted().joined(separator: ",")
        return (try? Data(text.utf8).write(to: SnowPaths.file(name), options: SnowPaths.writeOptions)) != nil
    }

    private static func read() -> Set<Int64>? {
        let url = SnowPaths.file(name)
        if let data = try? Data(contentsOf: url) {
            return parse(String(decoding: data, as: UTF8.self))
        }
        if FileManager.default.fileExists(atPath: url.path) { return nil }
        let defaults = UserDefaults(suiteName: SnowPaths.appGroup) ?? .standard
        guard let old = defaults.string(forKey: oldKey) else { return [] }
        let ids = parse(old)
        if !SnowPaths.isExtension, write(ids) {
            defaults.removeObject(forKey: oldKey)
        }
        return ids
    }

    public static func all() -> Set<Int64> {
        lock.lock()
        defer { lock.unlock() }
        return read() ?? []
    }

    public static func isOn(acc: Int64) -> Bool {
        all().contains(acc)
    }

    public static func set(_ on: Bool, acc: Int64) {
        lock.lock()
        guard var ids = read() else {
            lock.unlock()
            NSLog("snow: muted_accounts.txt locked, change dropped")
            return
        }
        if on { ids.insert(acc) } else { ids.remove(acc) }
        let defaults = UserDefaults(suiteName: SnowPaths.appGroup) ?? .standard
        if write(ids) {
            defaults.removeObject(forKey: oldKey)
        } else {
            defaults.set(ids.map { String($0) }.sorted().joined(separator: ","), forKey: oldKey)
        }
        let calls = Array(observers.values)
        lock.unlock()
        let call = { calls.forEach { $0() } }
        // tolko na main
        if Thread.isMainThread { call() } else { DispatchQueue.main.async(execute: call) }
    }

    @discardableResult
    public static func observe(_ handler: @escaping () -> Void) -> Int {
        lock.lock()
        defer { lock.unlock() }
        lastId += 1
        observers[lastId] = handler
        return lastId
    }

    public static func stopObserving(_ id: Int) {
        lock.lock()
        observers[id] = nil
        lock.unlock()
    }
}
