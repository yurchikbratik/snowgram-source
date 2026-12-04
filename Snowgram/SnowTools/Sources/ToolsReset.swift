import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import SnowSettings
import SnowStrings

public enum ToolsReset {
    private static let meta: [StorageUsageStats.CategoryKey] = [.stickers, .avatars, .misc, .stories]
    private static let all: [StorageUsageStats.CategoryKey] = [.photos, .videos, .files, .music, .stickers, .avatars, .misc, .stories]

    public static func settings(_ host: ToolsHost) {
        host.confirm(title: L("settings.resetSnowgram"), text: L("settings.switchesNumbers"), button: L("udl.reset"), destructive: true) {
            SnowSettings.shared.resetAll()
            host.refresh()
            host.askRestart(L("settings.settingsReset"))
        }
    }

    public static func metadata(_ host: ToolsHost) {
        host.confirm(title: L("settings.resetMetadata2"), text: L("settings.cacheStickers"), button: L("chat.clear"), destructive: true) {
            clear(host, meta, resetSettings: false)
        }
    }

    public static func everything(_ host: ToolsHost) {
        host.confirm(title: L("settings.resetAll2"), text: L("settings.allCache"), button: L("udl.reset"), destructive: true) {
            clear(host, all, resetSettings: true)
        }
    }

    private static func clear(_ host: ToolsHost, _ categories: [StorageUsageStats.CategoryKey], resetSettings: Bool) {
        let _ = (host.shared.activeAccountContexts
        |> take(1)
        |> deliverOnMainQueue).start(next: { result in
            var left = result.accounts.count
            let finish = {
                if resetSettings {
                    SnowSettings.shared.resetAll()
                    host.refresh()
                }
                host.message(L("settings.cacheCleared"))
            }
            if left == 0 {
                finish()
                return
            }
            for (_, context, _) in result.accounts {
                let _ = (context.engine.resources.clearStorage(peerId: nil, categories: categories, includeMessages: [], excludeMessages: [])
                |> deliverOnMainQueue).start(completed: {
                    left -= 1
                    if left == 0 { finish() }
                })
            }
        })
    }
}
