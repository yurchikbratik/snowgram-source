/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import SnowStorage

public final class SkrChats {
    public static let shared = SkrChats()

    private struct Table: Codable {
        var accounts: [String: [Int64]] = [:]
    }

    private let file = JSONFile<Table>(name: "hidden_chats.json", fallback: Table())
    private let lock = NSLock()
    private var cache: [Int64: Set<Int64>] = [:]
    private var cachedRevision: Int?
    private var observers: [Int: () -> Void] = [:]
    private var lastId = 0
    private var bumps = 0

    private init() {
        SnowCaches.afterUnlock { [weak self] in self?.notifyLists() }
    }

    public static func stored(peer: String?, acc: Int64?) -> Bool {
        guard let peer, let id = Int64(peer) else { return false }
        let table = JSONFile<Table>(name: "hidden_chats.json", fallback: Table()).value
        if let acc {
            return table.accounts[String(acc)]?.contains(id) ?? false
        }
        return table.accounts.values.contains { $0.contains(id) }
    }

    public var epoch: Int {
        lock.lock()
        defer { lock.unlock() }
        return bumps + file.revision
    }

    private func load() {
        let rev = file.revision
        guard let table = file.checked, cachedRevision != rev else { return }
        cachedRevision = rev
        var next: [Int64: Set<Int64>] = [:]
        for (key, ids) in table.accounts {
            if let acc = Int64(key) { next[acc] = Set(ids) }
        }
        cache = next
    }

    public func ids(acc: Int64) -> Set<Int64> {
        lock.lock()
        defer { lock.unlock() }
        load()
        return cache[acc] ?? []
    }

    public func any(acc: Int64) -> Bool {
        !ids(acc: acc).isEmpty
    }

    public var anyAcc: Bool {
        lock.lock()
        defer { lock.unlock() }
        load()
        return cache.values.contains { !$0.isEmpty }
    }

    public func has(acc: Int64, peer: Int64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        load()
        return cache[acc]?.contains(peer) ?? false
    }

    public func hide(acc: Int64, peers: [Int64]) {
        change(acc) { $0.formUnion(peers) }
    }

    public func show(acc: Int64, peers: [Int64]) {
        change(acc) { $0.subtract(peers) }
    }

    public func notifyLists() {
        lock.lock()
        bumps += 1
        let all = Array(observers.values)
        lock.unlock()
        all.forEach { $0() }
    }

    private func change(_ acc: Int64, _ body: (inout Set<Int64>) -> Void) {
        let key = String(acc)
        var changed = false
        file.update { table in
            var ids = Set(table.accounts[key] ?? [])
            let before = ids
            body(&ids)
            if ids != before {
                table.accounts[key] = ids.sorted()
                changed = true
            }
        }
        if changed { notifyLists() }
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
}
