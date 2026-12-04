import Foundation
import Postbox
import SwiftSignalKit

private let syncPushKeys: Set<String> = ["MESSAGE_DELETED", "READ_HISTORY", "READ_REACTION", "READ_STORIES", "MESSAGE_MUTED", "SESSION_REVOKE"]

public func rawAlertPayload(userInfo: [AnyHashable: Any]) -> Data? {
    if userInfo["peerId"] != nil {
        return nil
    }
    guard var encryptedPayload = userInfo["p"] as? String else {
        return nil
    }
    encryptedPayload = encryptedPayload.replacingOccurrences(of: "-", with: "+")
    encryptedPayload = encryptedPayload.replacingOccurrences(of: "_", with: "/")
    while encryptedPayload.count % 4 != 0 {
        encryptedPayload.append("=")
    }
    guard let data = Data(base64Encoded: encryptedPayload), data.count > 24 else {
        return nil
    }
    return data
}

public func staleRawAlerts(postbox: Postbox, key: MasterNotificationKey, alerts: [(identifier: String, payload: Data)], readUpTo: MessageId?, deleted: [MessageId]) -> Signal<[String], NoError> {
    var remove: [String] = []
    var messages: [(identifier: String, messageId: MessageId)] = []
    for alert in alerts {
        guard let decrypted = decryptedNotificationPayload(key: key, data: alert.payload) else {
            continue
        }
        guard let json = (try? JSONSerialization.jsonObject(with: decrypted, options: [])) as? [String: Any] else {
            continue
        }
        if let locKey = json["loc-key"] as? String, syncPushKeys.contains(locKey) {
            remove.append(alert.identifier)
            continue
        }
        var peerId: PeerId?
        if let value = (json["from_id"] as? String).flatMap({ Int64($0) }) {
            peerId = PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(value))
        } else if let value = (json["chat_id"] as? String).flatMap({ Int64($0) }) {
            peerId = PeerId(namespace: Namespaces.Peer.CloudGroup, id: PeerId.Id._internalFromInt64Value(value))
        } else if let value = (json["channel_id"] as? String).flatMap({ Int64($0) }) {
            peerId = PeerId(namespace: Namespaces.Peer.CloudChannel, id: PeerId.Id._internalFromInt64Value(value))
        }
        guard let peerId = peerId, let messageIdValue = (json["msg_id"] as? String).flatMap({ Int32($0) }) else {
            continue
        }
        let messageId = MessageId(peerId: peerId, namespace: Namespaces.Message.Cloud, id: messageIdValue)
        if deleted.contains(messageId) {
            remove.append(alert.identifier)
        } else if let readUpTo = readUpTo, readUpTo.peerId == peerId, messageIdValue <= readUpTo.id {
            remove.append(alert.identifier)
        } else {
            messages.append((identifier: alert.identifier, messageId: messageId))
        }
    }
    if messages.isEmpty {
        return .single(remove)
    }
    let found = remove
    return postbox.transaction { transaction -> [String] in
        var result = found
        for item in messages {
            guard let readState = transaction.getCombinedPeerReadState(item.messageId.peerId) else {
                continue
            }
            for (namespace, state) in readState.states {
                if namespace != item.messageId.namespace {
                    continue
                }
                switch state {
                case let .idBased(maxIncomingReadId, _, _, _, _):
                    if maxIncomingReadId >= item.messageId.id {
                        result.append(item.identifier)
                    }
                case .indexBased:
                    break
                }
            }
        }
        return result
    }
}

public func staleRawAlerts(account: Account, alerts: [(identifier: String, payload: Data)]) -> Signal<[String], NoError> {
    return existingMasterNotificationsKey(postbox: account.postbox)
    |> take(1)
    |> mapToSignal { key -> Signal<[String], NoError> in
        guard let key = key else {
            return .single([])
        }
        return staleRawAlerts(postbox: account.postbox, key: key, alerts: alerts, readUpTo: nil, deleted: [])
    }
}
