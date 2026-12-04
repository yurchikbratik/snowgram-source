import Foundation
import SnowStorage

public enum MenuNotes {
    public static let maxLength = 1000

    private static let notes = JSONFile<[String: String]>(name: "chat_notes.json", fallback: [:])
    private static let hidden = JSONFile<[String: Bool]>(name: "chat_notes_hidden.json", fallback: [:])

    private static func takeOld(_ acc: Int64, _ peer: Int64) -> String {
        let key = "\(acc):\(peer)"
        let old = String(peer)
        if notes.value[old] != nil {
            notes.update { d in
                if d[key] == nil { d[key] = d[old] }
                d[old] = nil
            }
        }
        if hidden.value[old] != nil {
            hidden.update { d in
                if d[key] == nil { d[key] = d[old] }
                d[old] = nil
            }
        }
        return key
    }

    public static func note(acc: Int64, peer: Int64) -> String {
        notes.value[takeOld(acc, peer)] ?? ""
    }

    public static func set(acc: Int64, peer: Int64, note: String) {
        let key = takeOld(acc, peer)
        let value = String(note.prefix(maxLength))
        hidden.update { $0[key] = nil }
        notes.update { $0[key] = value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : value }
    }

    public static func banner(acc: Int64, peer: Int64) -> String {
        let n = note(acc: acc, peer: peer)
        if hidden.value["\(acc):\(peer)"] == true { return "" }
        return n.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func hideBanner(acc: Int64, peer: Int64) {
        let key = takeOld(acc, peer)
        hidden.update { $0[key] = true }
    }

    public static func preview(acc: Int64, peer: Int64, limit: Int = 40) -> String {
        let v = note(acc: acc, peer: peer).replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        return v.count <= limit ? v : String(v.prefix(limit)) + "\u{2026}"
    }
}
