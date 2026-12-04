import Foundation
import Postbox
import SwiftSignalKit
internal import TelegramApi

public func chatResolveUser(account: Account, userId: Int64) -> Signal<EnginePeer?, NoError> {
    if userId <= 0 {
        return .single(nil)
    }
    let peerId = PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(userId))
    let accountPeerId = account.peerId
    let postbox = account.postbox
    let network = account.network
    return postbox.transaction { transaction -> EnginePeer? in
        return transaction.getPeer(peerId).flatMap(EnginePeer.init)
    }
    |> mapToSignal { peer -> Signal<EnginePeer?, NoError> in
        if let peer {
            return .single(peer)
        }
        return network.request(Api.functions.users.getUsers(id: [.inputUser(.init(userId: userId, accessHash: 0))]))
        |> `catch` { _ -> Signal<[Api.User], NoError> in
            return .single([])
        }
        |> mapToSignal { users -> Signal<EnginePeer?, NoError> in
            let found = users.filter { user in
                if case .userEmpty = user { return false }
                return true
            }
            if found.isEmpty {
                return .single(nil)
            }
            return postbox.transaction { transaction -> EnginePeer? in
                updatePeers(transaction: transaction, accountPeerId: accountPeerId, peers: AccumulatedPeers(users: found))
                return transaction.getPeer(peerId).flatMap(EnginePeer.init)
            }
        }
    }
}
