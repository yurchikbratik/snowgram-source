/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import UIKit

public protocol SnowCache: AnyObject {
    func reset()
    func flush()
}

public enum SnowCaches {
    private final class Ref {
        weak var item: SnowCache?
        init(_ item: SnowCache) { self.item = item }
    }

    private static let lock = NSLock()
    private static var refs: [Ref] = []
    private static var blocked = false
    private static var unlocks = 0

    private static var unlockHandlers: [() -> Void] = []

    private static let unlockObserver = NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil, queue: .main) { _ in
        SnowCaches.lock.lock()
        SnowCaches.unlocks += 1
        let handlers = SnowCaches.unlockHandlers
        SnowCaches.lock.unlock()
        handlers.forEach { $0() }
    }

    private static let backgroundObservers: [NSObjectProtocol] = {
        if SnowPaths.isExtension { return [] }
        let c = NotificationCenter.default
        return [UIApplication.didEnterBackgroundNotification, UIApplication.willTerminateNotification].map {
            c.addObserver(forName: $0, object: nil, queue: nil) { _ in SnowCaches.flushAll() }
        }
    }()

    public static func afterUnlock(_ handler: @escaping () -> Void) {
        _ = unlockObserver
        lock.lock()
        unlockHandlers.append(handler)
        lock.unlock()
    }

    private static func flushAll() {
        lock.lock()
        let items = refs.compactMap { $0.item }
        lock.unlock()
        items.forEach { $0.flush() }
    }

    static func add(_ item: SnowCache) {
        _ = backgroundObservers
        lock.lock()
        refs.removeAll { $0.item == nil }
        refs.append(Ref(item))
        lock.unlock()
    }

    static var writesBlocked: Bool {
        lock.lock()
        defer { lock.unlock() }
        return blocked
    }

    static var unlockCount: Int {
        _ = unlockObserver
        lock.lock()
        defer { lock.unlock() }
        return unlocks
    }

    public static func replacingFiles(_ body: () -> Void) {
        lock.lock()
        blocked = true
        lock.unlock()
        resetAll()
        body()
        resetAll()
        lock.lock()
        blocked = false
        lock.unlock()
    }

    public static func resetInExtension() {
        if SnowPaths.isExtension {
            resetAll()
        }
    }

    private static func resetAll() {
        lock.lock()
        let items = refs.compactMap { $0.item }
        lock.unlock()
        items.forEach { $0.reset() }
    }
}

public final class JSONFile<Value: Codable>: SnowCache {
    private enum Loaded {
        case ok(Value)
        case none
        case locked
    }

    private let url: URL
    private let fallback: Value
    private let emptyData: Data?
    private let lock = NSLock()
    private let writeLock = NSLock()
    private let queue = DispatchQueue(label: "snow.file", qos: .utility)

    private var cached: Value?
    private var dirty = false
    private var locked = false
    private var retryAt: CFAbsoluteTime = 0
    private var lockedAtUnlock = 0
    private var stamp: Date?
    private var stampCheckedAt: CFAbsoluteTime = 0
    public private(set) var revision = 0

    public init(name: String, fallback: Value) {
        self.url = SnowPaths.file(name)
        self.fallback = fallback
        self.emptyData = JSONFile.sorted(fallback)
        SnowCaches.add(self)
    }

    public var value: Value {
        lock.lock()
        defer { lock.unlock() }
        return load()
    }

    public var checked: Value? {
        lock.lock()
        defer { lock.unlock() }
        let v = load()
        return locked ? nil : v
    }

    public func update(_ change: (inout Value) -> Void) {
        let ext = SnowPaths.isExtension
        if ext { writeLock.lock() }
        lock.lock()
        var next = load(force: true)
        if locked {
            lock.unlock()
            if ext { writeLock.unlock() }
            NSLog("snow: %@ locked, change dropped", url.lastPathComponent)
            return
        }
        change(&next)
        cached = next
        revision += 1
        if ext {
            lock.unlock()
            write(next)
            writeLock.unlock()
            return
        }
        let schedule = !dirty
        dirty = true
        lock.unlock()
        if schedule {
            queue.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.save()
            }
        }
    }

    @discardableResult
    public func save() -> Bool {
        writeLock.lock()
        defer { writeLock.unlock() }
        lock.lock()
        let snapshot = locked ? nil : cached
        dirty = false
        lock.unlock()
        guard let snapshot else { return false }
        return write(snapshot)
    }

    public func flush() {
        lock.lock()
        let pending = dirty
        lock.unlock()
        if pending { save() }
    }

    public func clear() {
        update { $0 = fallback }
    }

    public func remove() {
        writeLock.lock()
        lock.lock()
        try? FileManager.default.removeItem(at: url)
        try? FileManager.default.removeItem(at: prevURL)
        cached = nil
        dirty = false
        lock.unlock()
        writeLock.unlock()
    }

    public func reset() {
        queue.sync {}
        writeLock.lock()
        lock.lock()
        cached = nil
        dirty = false
        locked = false
        revision += 1
        lock.unlock()
        writeLock.unlock()
    }

    private var prevURL: URL {
        url.deletingLastPathComponent().appendingPathComponent(url.lastPathComponent + ".prev")
    }

    private func isEmpty(_ v: Value) -> Bool {
        guard let emptyData, let data = JSONFile.sorted(v) else { return false }
        return data == emptyData
    }

    @discardableResult
    private func write(_ v: Value) -> Bool {
        if SnowCaches.writesBlocked { return false }
        guard let data = try? JSONEncoder().encode(v) else { return false }
        if isEmpty(v) {
            try? FileManager.default.removeItem(at: prevURL)
        } else if let old = try? Data(contentsOf: url), !old.isEmpty, old != data, let oldValue = try? JSONDecoder().decode(Value.self, from: old), !isEmpty(oldValue) {
            try? old.write(to: prevURL, options: SnowPaths.writeOptions)
        }
        guard (try? data.write(to: url, options: SnowPaths.writeOptions)) != nil else { return false }
        let s = fileStamp()
        lock.lock()
        stamp = s
        lock.unlock()
        return true
    }

    private func fileStamp() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    private func changedOnDisk(force: Bool) -> Bool {
        let now = CFAbsoluteTimeGetCurrent()
        if !force && now - stampCheckedAt < 1 { return false }
        stampCheckedAt = now
        return fileStamp() != stamp
    }

    private func load(force: Bool = false) -> Value {
        if let cached {
            if dirty || !changedOnDisk(force: force) {
                return cached
            }
            self.cached = nil
        }
        let unlocks = SnowCaches.unlockCount
        if locked && CFAbsoluteTimeGetCurrent() < retryAt && unlocks == lockedAtUnlock {
            return fallback
        }
        let s = fileStamp()
        switch read() {
        case .ok(let v):
            locked = false
            cached = v
            revision += 1
            stamp = s
            return v
        case .none:
            locked = false
            cached = fallback
            revision += 1
            stamp = fileStamp()
            return fallback
        case .locked:
            locked = true
            retryAt = CFAbsoluteTimeGetCurrent() + 5
            lockedAtUnlock = unlocks
            return fallback
        }
    }

    private func read() -> Loaded {
        let loaded = readFile()
        switch loaded {
        case .locked:
            return loaded
        case .ok(let v) where !isEmpty(v):
            return loaded
        default:
            break
        }
        if !SnowCaches.writesBlocked, let data = try? Data(contentsOf: prevURL), !data.isEmpty, let v = try? JSONDecoder().decode(Value.self, from: data), !isEmpty(v) {
            NSLog("snow: %@ restored from prev", url.lastPathComponent)
            try? data.write(to: url, options: SnowPaths.writeOptions)
            return .ok(v)
        }
        return loaded
    }

    private func readFile() -> Loaded {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return .none }
        guard let data = try? Data(contentsOf: url) else { return .locked }
        if data.isEmpty { return .none }
        if let v = try? JSONDecoder().decode(Value.self, from: data) {
            return .ok(v)
        }
        let bad = url.deletingLastPathComponent().appendingPathComponent("\(url.lastPathComponent).bad-\(Int(Date().timeIntervalSince1970))")
        if (try? fm.moveItem(at: url, to: bad)) != nil {
            return .none
        }
        return .locked
    }

    private static func sorted(_ v: Value) -> Data? {
        let e = JSONEncoder()
        e.outputFormatting = .sortedKeys
        return try? e.encode(v)
    }
}
