import Foundation
import SnowStrings

public enum ProfVozrast {
    public struct Ocenka {
        public let seconds: Int64
        public let marginDays: Int
        public let beyond: Bool
    }

    private static let baseDay: Int64 = 15931

    private static let ids: [Int64] = [
        0, 2768409, 7679610, 11538514, 15835244, 44634663, 46145305, 54845238, 63263518, 101260938,
        103258382, 111220210, 122600695, 124872445, 130029930, 133909606, 143445125, 157242073,
        171295414, 181783990, 222021233, 225034354, 278941742, 285253072, 294851037, 297621225,
        328594461, 337808429, 369669043, 400169472, 805158066, 1974255900, 5031711230, 5045293264,
        5070164216, 5210565134, 5288930461, 5308260177, 5433708969, 5505809357, 5546930145,
        5598262640, 5735455201, 5795660441, 5862080962, 5983753471, 6277658932, 6326011828,
        6523424924, 6545049031, 6829119388, 6854829938, 6947316117, 7002435197, 7104310277,
        7242296450, 7254607307, 7293965553, 7409259451, 7458668365, 7793034911, 7832006200,
        7899152800, 8179125032, 8369442459, 8461579295, 8480708838, 8559682245
    ]

    private static let days: [Int] = [
        0, 79, 139, 171, 191, 265, 275, 403, 440, 569, 655, 670, 717, 734, 766, 784, 839, 861, 938, 970,
        1029, 1039, 1123, 1162, 1194, 1220, 1233, 1288, 1325, 1447, 2162, 2981, 3038, 3074, 3118, 3133, 3148,
        3176, 3232, 3264, 3285, 3333, 3343, 3405, 3451, 3477, 3546, 3614, 3733, 3791, 3813, 3823, 3833, 3888,
        3955, 3973, 3991, 4018, 4045, 4067, 4166, 4190, 4321, 4347, 4406, 4440, 4466, 4472
    ]

    private static let idsPerDay: Double = 3000000.0

    public static func ocenka(userId: Int64) -> Ocenka? {
        if userId <= 0 { return nil }
        let last = ids.count - 1
        let day: Double
        var beyond = false
        if userId >= ids[last] {
            day = Double(days[last]) + Double(userId - ids[last]) / idsPerDay
            beyond = true
        } else {
            var i = 1
            while i < ids.count && ids[i] < userId {
                i += 1
            }
            let lo = ids[i - 1]
            let hi = ids[i]
            let f: Double = hi == lo ? 0 : Double(userId - lo) / Double(hi - lo)
            day = Double(days[i - 1]) + Double(days[i] - days[i - 1]) * f
        }
        let seconds = (baseDay + Int64(day.rounded())) * 86400
        let now = Int64(Date().timeIntervalSince1970)
        return Ocenka(seconds: min(seconds, now), marginDays: margin(userId), beyond: beyond)
    }

    private static func margin(_ userId: Int64) -> Int {
        if userId < 400000000 { return 30 }
        if userId < 3000000000 { return 150 }
        if userId < 6000000000 { return 70 }
        if userId < 7000000000 { return 80 }
        if userId < 8000000000 { return 110 }
        return 120
    }

    private static let lock = NSLock()
    private static var formatter: (code: String, value: DateFormatter)?

    public static func month(_ o: Ocenka) -> String {
        let code = SnowLang.code
        lock.lock()
        defer { lock.unlock() }
        let f: DateFormatter
        if let cached = formatter, cached.code == code {
            f = cached.value
        } else {
            f = DateFormatter()
            f.locale = Locale(identifier: code)
            f.calendar = Calendar(identifier: .gregorian)
            f.timeZone = TimeZone(identifier: "UTC") ?? TimeZone.current
            if code == "zh" || code == "ja" {
                f.setLocalizedDateFormatFromTemplate("yyyyMMMM")
            } else {
                f.dateFormat = "LLLL yyyy"
            }
            formatter = (code, f)
        }
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(o.seconds)))
    }

    public static func text(userId: Int64) -> String? {
        guard let o = ocenka(userId: userId) else { return nil }
        let t = month(o)
        return o.beyond ? t + L("znak.later") : t
    }
}
