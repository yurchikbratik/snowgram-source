import Foundation
import SnowStorage

public struct PrzThread: Codable, Hashable {
    public enum Kind: Int, Codable {
        case discussion, saved
    }

    public let acc: Int64
    public let peer: Int64
    public let thread: Int64
    public let kind: Kind

    public init(acc: Int64, peer: Int64, thread: Int64, kind: Kind) {
        self.acc = acc
        self.peer = peer
        self.thread = thread
        self.kind = kind
    }
}

public final class PrzHeld {
    public static let shared = PrzHeld()

    private struct Chat: Codable, Hashable {
        var acc: Int64
        var peer: Int64
    }

    private let chats = JSONFile<Set<Chat>>(name: "prz_reads.json", fallback: [])
    private let threads = JSONFile<[PrzThread: Int32]>(name: "prz_threads.json", fallback: [:])
    private let seen = JSONFile<[Chat: Set<Int32>]>(name: "prz_seen.json", fallback: [:])
    private let secretSeen = JSONFile<[Chat: Set<Int64>]>(name: "prz_seen_secret.json", fallback: [:])

    private let lock = NSLock()
    private var openUntil: [Chat: Date] = [:]

    public func didReply(peer: Int64, acc: Int64) {
        lock.lock()
        openUntil[Chat(acc: acc, peer: peer)] = Date().addingTimeInterval(60)
        lock.unlock()
    }

    public func hold(peer: Int64, acc: Int64) -> Bool {
        guard hidden(peer, acc) else { return false }
        chats.update { $0.insert(Chat(acc: acc, peer: peer)) }
        chats.save()
        return true
    }

    public func hold(_ read: PrzThread, maxId: Int32) -> Bool {
        if hidden(read.peer, read.acc) {
            if (threads.value[read] ?? .min) < maxId {
                threads.update { $0[read] = maxId }
                threads.save()
            }
            return true
        }
        if let held = threads.value[read], held <= maxId {
            threads.update { $0[read] = nil }
            threads.save()
        }
        return false
    }

    public func hold(seen ids: [Int32], peer: Int64, acc: Int64) {
        add(ids, to: seen, Chat(acc: acc, peer: peer))
    }

    public func hold(secretSeen ids: [Int64], peer: Int64, acc: Int64) {
        add(ids, to: secretSeen, Chat(acc: acc, peer: peer))
    }

    public func releasedChats(acc: Int64) -> [Int64] {
        var out: [Int64] = []
        chats.update { set in
            for chat in set where chat.acc == acc && !Prz.hides(.read, peer: chat.peer, acc: acc) {
                out.append(chat.peer)
                set.remove(chat)
            }
        }
        if !out.isEmpty { chats.save() }
        return out
    }

    public func releasedThreads(acc: Int64) -> [(PrzThread, Int32)] {
        takeThreads { $0.acc == acc && !Prz.hides(.read, peer: $0.peer, acc: acc) }
    }

    public func threads(peer: Int64, acc: Int64) -> [(PrzThread, Int32)] {
        takeThreads { $0.acc == acc && $0.peer == peer }
    }

    public func releasedSeen(acc: Int64) -> [Int64: [Int32]] {
        take(from: seen, acc: acc)
    }

    public func releasedSecretSeen(acc: Int64) -> [Int64: [Int64]] {
        take(from: secretSeen, acc: acc)
    }

    private func hidden(_ peer: Int64, _ acc: Int64) -> Bool {
        guard Prz.hides(.read, peer: peer, acc: acc) else { return false }
        let chat = Chat(acc: acc, peer: peer)
        lock.lock()
        defer { lock.unlock() }
        if !PrzChats.shared.has(peer, acc: acc), let until = openUntil[chat] {
            if until > Date() { return false }
            openUntil[chat] = nil
        }
        return true
    }

    private func takeThreads(_ match: (PrzThread) -> Bool) -> [(PrzThread, Int32)] {
        var out: [(PrzThread, Int32)] = []
        threads.update { all in
            for (read, maxId) in all where match(read) {
                out.append((read, maxId))
                all[read] = nil
            }
        }
        if !out.isEmpty { threads.save() }
        return out
    }

    private func take<T: Hashable & Codable>(from file: JSONFile<[Chat: Set<T>]>, acc: Int64) -> [Int64: [T]] {
        var out: [Int64: [T]] = [:]
        file.update { all in
            for (chat, ids) in all where chat.acc == acc && !Prz.hides(.read, peer: chat.peer, acc: acc) {
                out[chat.peer] = Array(ids)
                all[chat] = nil
            }
        }
        if !out.isEmpty { file.save() }
        return out
    }

    private func add<T: Hashable & Codable>(_ ids: [T], to file: JSONFile<[Chat: Set<T>]>, _ chat: Chat) {
        guard !ids.isEmpty else { return }
        file.update { $0[chat, default: []].formUnion(ids) }
        file.save()
    }
}
