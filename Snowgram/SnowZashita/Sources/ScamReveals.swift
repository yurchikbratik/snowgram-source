import Foundation
import SnowStorage
import SnowStrings

public enum ScamMask {
    public static let revealData = "snowgram:reveal"

    public static var placeholder: String {
        L("skr.messageHidden")
    }

    public static var revealTitle: String {
        L("skr.showAnyway")
    }
}

private struct Table: Codable {
    var keys: [String] = []
}

public final class ScamReveals {
    public static let shared = ScamReveals()

    private static let limit = 4000

    private let file = JSONFile<Table>(name: "scam_reveals.json", fallback: Table())
    private let lock = NSLock()
    private var loaded = -1
    private var keys = Set<String>()

    private init() {}

    private static func key(_ acc: Int64, _ peer: Int64, _ namespace: Int32, _ id: Int32) -> String {
        "\(acc):\(peer):\(namespace):\(id)"
    }

    public func isRevealed(acc: Int64, peer: Int64, namespace: Int32, id: Int32) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if file.checked != nil, loaded != file.revision {
            loaded = file.revision
            keys = Set(file.value.keys)
        }
        return !keys.isEmpty && keys.contains(ScamReveals.key(acc, peer, namespace, id))
    }

    public func reveal(acc: Int64, peer: Int64, namespace: Int32, id: Int32) {
        let key = ScamReveals.key(acc, peer, namespace, id)
        guard let table = file.checked, !table.keys.contains(key) else { return }
        file.update { t in
            t.keys.append(key)
            if t.keys.count > ScamReveals.limit {
                t.keys.removeFirst(t.keys.count - ScamReveals.limit)
            }
        }
    }
}
