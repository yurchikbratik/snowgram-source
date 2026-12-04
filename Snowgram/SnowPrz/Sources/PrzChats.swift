import Foundation
import SnowStorage

public final class PrzChats {
    public static let shared = PrzChats()

    private struct Item: Codable, Hashable {
        var acc: Int64?
        var peer: Int64
        var off = false
    }

    private let file = JSONFile<[Item]>(name: "prz_chats.json", fallback: [])
    private let lock = NSLock()

    private init() {}

    public func has(_ peer: Int64, acc: Int64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let items = file.value
        if items.contains(Item(acc: acc, peer: peer)) {
            return true
        }
        return items.contains(Item(acc: nil, peer: peer)) && !items.contains(Item(acc: acc, peer: peer, off: true))
    }

    public func hasAnywhere(_ peer: Int64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return file.value.contains { $0.peer == peer && !$0.off }
    }

    @discardableResult
    public func toggle(_ peer: Int64, acc: Int64) -> Bool {
        let on = !has(peer, acc: acc)
        lock.lock()
        file.update { items in
            items.removeAll { $0.peer == peer && $0.acc == acc }
            if on {
                items.append(Item(acc: acc, peer: peer))
            } else if items.contains(where: { $0.peer == peer && $0.acc == nil }) {
                items.append(Item(acc: acc, peer: peer, off: true))
            }
        }
        file.save()
        lock.unlock()
        return on
    }
}
