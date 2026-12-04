import Foundation
import SnowStorage

public enum ProfDaty {
    private static let file = JSONFile<[String: Int32]>(name: "snowgram_join_dates.json", fallback: [:])

    public static func get(acc: Int64, chat: Int64) -> Int32 {
        file.value["\(acc):\(chat)"] ?? 0
    }

    public static func set(acc: Int64, chat: Int64, _ seconds: Int32) {
        if seconds <= 0 { return }
        file.update { $0["\(acc):\(chat)"] = seconds }
    }

    public static func format(_ seconds: Int32, time: Bool = false) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = time ? "dd.MM.yyyy HH:mm" : "dd.MM.yyyy"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(seconds)))
    }
}

public enum ProfEpoch {
    public static let didChange = Notification.Name("ProfEpochDidChange")

    private static let lock = NSLock()
    private static var lastPost: Double = 0
    private static var scheduled = false

    public static func bump() {
        lock.lock()
        if scheduled {
            lock.unlock()
            return
        }
        scheduled = true
        let delay = max(0, lastPost + 2.0 - CFAbsoluteTimeGetCurrent())
        lock.unlock()
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            ProfEpoch.lock.lock()
            ProfEpoch.scheduled = false
            ProfEpoch.lastPost = CFAbsoluteTimeGetCurrent()
            ProfEpoch.lock.unlock()
            NotificationCenter.default.post(name: ProfEpoch.didChange, object: nil)
        }
    }
}
