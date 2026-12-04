import Foundation
import Postbox
internal import TelegramApi
import SwiftSignalKit
import SnowPrz

func przSkipsThread(acc: PeerId?, peerId: PeerId, threadId: Int64, maxId: Int32, kind: PrzThread.Kind) -> Bool {
    guard let acc else { return Prz.hidesRead(peer: peerId.toInt64()) }
    return PrzHeld.shared.hold(PrzThread(acc: acc.toInt64(), peer: peerId.toInt64(), thread: threadId, kind: kind), maxId: maxId)
}

func przKeepHeldReads(transaction: Transaction, acc: PeerId, readStates: [PeerId: [MessageId.Namespace: PeerReadState]]) -> [PeerId: [MessageId.Namespace: PeerReadState]] {
    var out = readStates
    for (peerId, states) in readStates {
        guard case let .idBased(maxIn, maxOut, maxKnown, count, marked)? = states[Namespaces.Message.Cloud] else { continue }
        if !Prz.hides(.read, peer: peerId.toInt64(), acc: acc.toInt64()) { continue }
        guard case let .idBased(localIn, _, _, localCount, localMarked)? = transaction.getPeerReadStates(peerId)?.first(where: { $0.0 == Namespaces.Message.Cloud })?.1 else { continue }
        if localReadMarkIsAheadOfServer(localMaxIncomingReadId: localIn, serverMaxIncomingReadId: maxIn, serverCount: count, serverMarkedUnread: marked) {
            out[peerId]?[Namespaces.Message.Cloud] = .idBased(maxIncomingReadId: localIn, maxOutgoingReadId: maxOut, maxKnownId: maxKnown, count: localCount, markedUnread: localMarked)
        }
    }
    return out
}

func przPushReadNow(network: Network, postbox: Postbox, stateManager: AccountStateManager, peerId: PeerId) {
    let acc = stateManager.accountPeerId.toInt64()
    PrzHeld.shared.didReply(peer: peerId.toInt64(), acc: acc)
    let _ = pushPeerReadState(network: network, postbox: postbox, stateManager: stateManager, peerId: peerId, willValidate: false).startStandalone(error: { _ in })
    przSendThreads(network: network, postbox: postbox, PrzHeld.shared.threads(peer: peerId.toInt64(), acc: acc))
}

private func przSendThreads(network: Network, postbox: Postbox, _ items: [(PrzThread, Int32)]) {
    if items.isEmpty { return }
    let _ = (postbox.transaction { transaction -> Void in
        for (t, maxId) in items {
            guard let inputPeer = transaction.getPeer(PeerId(t.peer)).flatMap(apiInputPeer) else { continue }
            switch t.kind {
            case .discussion:
                let _ = network.request(Api.functions.messages.readDiscussion(peer: inputPeer, msgId: Int32(clamping: t.thread), readMaxId: maxId)).start()
            case .saved:
                guard let sub = transaction.getPeer(PeerId(t.thread)).flatMap(apiInputPeer) else { continue }
                let _ = network.request(Api.functions.messages.readSavedHistory(parentPeer: inputPeer, peer: sub, maxId: maxId)).start()
            }
        }
    }).start()
}

func przHoldMention(postbox: Postbox, stateManager: AccountStateManager, id: MessageId) -> Signal<Void, NoError> {
    if id.namespace == Namespaces.Message.Cloud {
        PrzHeld.shared.hold(seen: [id.id], peer: id.peerId.toInt64(), acc: stateManager.accountPeerId.toInt64())
    }
    return postbox.transaction { transaction -> Void in
        transaction.setPendingMessageAction(type: .consumeUnseenPersonalMessage, id: id, action: nil)
        transaction.updateMessage(id, update: { msg in
            let fwd = msg.forwardInfo.flatMap { StoreMessageForwardInfo(authorId: $0.author?.id, sourceId: $0.source?.id, sourceMessageId: $0.sourceMessageId, date: $0.date, authorSignature: $0.authorSignature, psaType: $0.psaType, flags: $0.flags) }
            var attributes = msg.attributes
            if let i = attributes.firstIndex(where: { ($0 as? ConsumablePersonalMentionMessageAttribute)?.consumed == false }) {
                attributes[i] = ConsumablePersonalMentionMessageAttribute(consumed: true, pending: false)
            }
            var tags = msg.tags
            tags.remove(.unseenPersonalMessage)
            return .update(StoreMessage(id: msg.id, customStableId: nil, globallyUniqueId: msg.globallyUniqueId, groupingKey: msg.groupingKey, threadId: msg.threadId, timestamp: msg.timestamp, flags: StoreMessageFlags(msg.flags), tags: tags, globalTags: msg.globalTags, localTags: msg.localTags, forwardInfo: fwd, authorId: msg.author?.id, text: msg.text, attributes: attributes, media: msg.media))
        })
    }
}

func przHoldSecretSeen(peerId: PeerId, acc: PeerId, globallyUniqueId: Int64?) -> Bool {
    if !Prz.hides(.read, peer: peerId.toInt64(), acc: acc.toInt64()) { return false }
    if let globallyUniqueId {
        PrzHeld.shared.hold(secretSeen: [globallyUniqueId], peer: peerId.toInt64(), acc: acc.toInt64())
    }
    return true
}

public extension TelegramEngine.Messages {
    func snowReleaseHeldReads() {
        let account = self.account
        let acc = account.peerId.toInt64()
        for peer in PrzHeld.shared.releasedChats(acc: acc) {
            przPushReadNow(network: account.network, postbox: account.postbox, stateManager: account.stateManager, peerId: PeerId(peer))
        }
        przSendThreads(network: account.network, postbox: account.postbox, PrzHeld.shared.releasedThreads(acc: acc))
        let seen = PrzHeld.shared.releasedSeen(acc: acc)
        let secret = PrzHeld.shared.releasedSecretSeen(acc: acc)
        if seen.isEmpty && secret.isEmpty { return }
        let _ = (account.postbox.transaction { transaction -> Void in
            addSynchronizeConsumeMessageContentsOperation(transaction: transaction, messageIds: seen.flatMap { peer, ids in
                ids.map { MessageId(peerId: PeerId(peer), namespace: Namespaces.Message.Cloud, id: $0) }
            })
            for (peer, ids) in secret {
                let peerId = PeerId(peer)
                guard !ids.isEmpty, let state = transaction.getPeerChatState(peerId) as? SecretChatState else { continue }
                let layer: SecretChatLayer
                switch state.embeddedState {
                case .terminated, .handshake: continue
                case .basicLayer: layer = .layer8
                case let .sequenceBasedLayer(seq): layer = seq.layerNegotiationState.activeLayer.secretChatLayer
                }
                let updated = addSecretChatOutgoingOperation(transaction: transaction, peerId: peerId, operation: .readMessagesContent(layer: layer, actionGloballyUniqueId: Int64.random(in: Int64.min ... Int64.max), globallyUniqueIds: ids), state: state)
                if updated != state {
                    transaction.setPeerChatState(peerId, state: updated)
                }
            }
        }).start()
    }
}
