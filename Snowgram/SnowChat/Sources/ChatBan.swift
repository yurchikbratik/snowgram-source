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

public final class ChatBan {
    public static let shared = ChatBan()

    private let file = JSONFile<[Int64]>(name: "shadow_ban.json", fallback: [])
    private let lock = NSLock()
    private var set = Set<Int64>()
    private var setRevision = -1
    private var observers: [Int: () -> Void] = [:]
    private var lastId = 0

    private init() {
        // posle zamka obnovit
        SnowCaches.afterUnlock { [weak self] in self?.notify() }
    }

    private var current: Set<Int64> {
        lock.lock()
        defer { lock.unlock() }
        let items = file.value
        if file.revision != setRevision {
            set = Set(items)
            setRevision = file.revision
        }
        return set
    }

    public func has(_ peer: Int64) -> Bool {
        current.contains(peer)
    }

    public var isEmpty: Bool { current.isEmpty }

    public var all: [Int64] { current.sorted() }

    public func add(_ peer: Int64) {
        guard peer != 0 else { return }
        guard !has(peer) else { return }
        file.update { list in
            list.append(peer)
        }
        file.save()
        notify()
    }

    public func remove(_ peer: Int64) {
        if !has(peer) { return }
        file.update { $0.removeAll { $0 == peer } }
        file.save()
        notify()
    }

    public func clear() {
        file.clear()
        file.save()
        notify()
    }

    @discardableResult
    public func observe(_ f: @escaping () -> Void) -> Int {
        lock.lock()
        defer { lock.unlock() }
        lastId += 1
        observers[lastId] = f
        return lastId
    }

    public func stopObserving(_ id: Int) {
        lock.lock()
        observers[id] = nil
        lock.unlock()
    }

    private func notify() {
        lock.lock()
        let all = Array(observers.values)
        lock.unlock()
        all.forEach { $0() }
    }
}
