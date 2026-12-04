import Foundation
import UserNotifications

public enum EmptyPush {
    public static func isEmpty(_ content: UNNotificationContent) -> Bool {
        return content.title.isEmpty && content.subtitle.isEmpty && content.body.isEmpty
    }

    public static func removeDelivered() {
        UNUserNotificationCenter.current().getDeliveredNotifications(completionHandler: { list in
            let ids = list.filter { isEmpty($0.request.content) }.map { $0.request.identifier }
            if !ids.isEmpty {
                UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
            }
        })
    }

    public static func removeSoon(identifier: String) {
        for delay in [0.3, 1.0, 2.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: {
                UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [identifier])
            })
        }
    }
}
