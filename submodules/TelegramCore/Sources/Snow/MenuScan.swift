import Foundation
import SwiftSignalKit
import Postbox

public func menuExportMessages(account: Account, peerId: EnginePeer.Id) -> Signal<(peer: EnginePeer?, messages: [EngineMessage]), NoError> {
    return account.postbox.transaction { transaction -> (peer: EnginePeer?, messages: [EngineMessage]) in
        var list: [EngineMessage] = []
        transaction.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: 30000) { message in
            list.append(EngineMessage(message))
            return true
        }
        return (transaction.getPeer(peerId).map(EnginePeer.init), list.reversed())
    }
}
