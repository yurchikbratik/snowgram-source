/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import UserNotifications
import SwiftSignalKit
import TelegramCore
import AccountContext
import SnowZashita

public func rawAlertsClean(sharedContext: SharedAccountContext) {
    EmptyPush.removeDelivered()
    UNUserNotificationCenter.current().getDeliveredNotifications(completionHandler: { list in
        var alerts: [(identifier: String, payload: Data)] = []
        for item in list {
            if let payload = rawAlertPayload(userInfo: item.request.content.userInfo) {
                alerts.append((identifier: item.request.identifier, payload: payload))
            }
        }
        if alerts.isEmpty { return }
        let _ = (sharedContext.activeAccountContexts
        |> take(1)
        |> mapToSignal { _, contexts, _ -> Signal<[String], NoError> in
            if contexts.isEmpty { return .single([]) }
            return combineLatest(contexts.map { _, context, _ in
                return staleRawAlerts(account: context.account, alerts: alerts)
            })
            |> map { $0.flatMap { $0 } }
        }
        |> deliverOnMainQueue).start(next: { ids in
            if !ids.isEmpty {
                UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
            }
        })
    })
}
