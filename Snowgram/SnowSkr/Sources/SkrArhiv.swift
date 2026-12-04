import Foundation
import SnowStorage

public struct SkrFolder: Codable, Equatable {
    public var id: Int64
    public var name: String
    public var peers: [Int64]
}

public final class SkrArhiv {
    public static let shared = SkrArhiv()

    private struct Table: Codable {
        var accounts: [String: [SkrFolder]] = [:]
        var active: [String: Int64]?
    }

    private let file = JSONFile<Table>(name: "archive_folders.json", fallback: Table())

    public func folders(acc: Int64) -> [SkrFolder] {
        file.value.accounts[String(acc)] ?? []
    }

    public func folder(acc: Int64, id: Int64) -> SkrFolder? {
        folders(acc: acc).first { $0.id == id }
    }

    public func folders(acc: Int64, containing peer: Int64) -> [SkrFolder] {
        folders(acc: acc).filter { $0.peers.contains(peer) }
    }

    @discardableResult
    public func create(acc: Int64, name: String) -> SkrFolder {
        let folder = SkrFolder(id: Int64(Date().timeIntervalSince1970 * 1000), name: name, peers: [])
        edit(acc) { $0.append(folder) }
        return folder
    }

    public func rename(acc: Int64, id: Int64, name: String) {
        edit(acc) { list in
            if let i = list.firstIndex(where: { $0.id == id }) { list[i].name = name }
        }
    }

    public func remove(acc: Int64, id: Int64) {
        edit(acc) { $0.removeAll { $0.id == id } }
    }

    public func setPeers(acc: Int64, id: Int64, peers: [Int64]) {
        edit(acc) { list in
            if let i = list.firstIndex(where: { $0.id == id }) { list[i].peers = peers }
        }
    }

    public func add(acc: Int64, id: Int64, peers: [Int64]) {
        edit(acc) { list in
            guard let i = list.firstIndex(where: { $0.id == id }) else { return }
            for peer in peers where !list[i].peers.contains(peer) {
                list[i].peers.append(peer)
            }
        }
    }

    public func removeFromAll(acc: Int64, peers: [Int64]) {
        let gone = Set(peers)
        edit(acc) { list in
            for i in list.indices { list[i].peers.removeAll { gone.contains($0) } }
        }
    }

    public func activeId(acc: Int64) -> Int64 {
        let table = file.value
        guard let id = table.active?[String(acc)], id != 0 else { return 0 }
        return (table.accounts[String(acc)] ?? []).contains { $0.id == id } ? id : 0
    }

    public func setActive(acc: Int64, id: Int64) {
        if activeId(acc: acc) == id { return }
        file.update { table in
            var active = table.active ?? [:]
            active[String(acc)] = id
            table.active = active
        }
        SkrChats.shared.notifyLists()
    }

    public func activeFilter(acc: Int64) -> Set<Int64>? {
        let id = activeId(acc: acc)
        guard id != 0, let folder = folder(acc: acc, id: id) else { return nil }
        return Set(folder.peers)
    }

    private func edit(_ acc: Int64, _ body: (inout [SkrFolder]) -> Void) {
        file.update { table in
            var list = table.accounts[String(acc)] ?? []
            body(&list)
            table.accounts[String(acc)] = list
        }
        SkrChats.shared.notifyLists()
    }
}
