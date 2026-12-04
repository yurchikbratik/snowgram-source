import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import SnowSettings

private var odnWatch: [Int64: Disposable] = [:]
private var odnDone = Set<EngineMessage.Id>()

func snowOdnPreload(context: AccountContext) {
    let acc = context.account.peerId.toInt64()
    if odnWatch[acc] != nil { return }
    odnWatch[acc] = (context.account.stateManager.notificationMessages
    |> deliverOnMainQueue).startStrict(next: { groups in
        if !SnowSettings.shared.odnPreload { return }
        for g in groups {
            for msg in g.0 {
                guard msg.flags.contains(.Incoming), msg.id.namespace == Namespaces.Message.Cloud, msg.id.peerId.namespace == Namespaces.Peer.CloudUser else { continue }
                guard msg.minAutoremoveOrClearTimeout == viewOnceTimeout else { continue }
                if !odnDone.insert(msg.id).inserted { continue }
                for media in msg.media {
                    if let image = media as? TelegramMediaImage {
                        if let r = largestImageRepresentation(image.representations) {
                            let _ = messageMediaImageInteractiveFetched(context: context, message: msg, image: image, resource: r.resource, userInitiated: false, storeToDownloadsPeerId: nil).startStandalone()
                        }
                        break
                    } else if let file = media as? TelegramMediaFile {
                        let _ = messageMediaFileInteractiveFetched(context: context, message: msg, file: file, userInitiated: false).startStandalone()
                        break
                    }
                }
            }
        }
    })
}
