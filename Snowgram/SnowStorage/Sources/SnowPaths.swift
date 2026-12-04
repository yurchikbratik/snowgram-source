import Foundation

public enum SnowPaths {
    public static let isExtension = Bundle.main.bundleURL.pathExtension == "appex"

    public static var bundleId: String {
        var id = Bundle.main.bundleIdentifier ?? ""
        if isExtension, let dot = id.lastIndex(of: ".") {
            id = String(id[..<dot])
        }
        return id
    }

    public static var appGroup: String {
        "group.\(bundleId)"
    }

    public static let container: URL = {
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) {
            return url
        }
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }()

    public static let protection: FileProtectionType = .completeUntilFirstUserAuthentication
    public static let writeOptions: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]

    public static let data: URL = {
        let url = container.appendingPathComponent("snowgram_data", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.protectionKey: protection])
        var u = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? u.setResourceValues(values)
        return url
    }()

    public static func file(_ name: String) -> URL {
        data.appendingPathComponent(name)
    }
}
