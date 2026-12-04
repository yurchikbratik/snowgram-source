import Foundation
import Postbox
internal import TelegramApi
import SwiftSignalKit

public struct ProfMoiPage {
    public let total: Int
    public let ids: [EngineMessage.Id]
    public let lowestId: Int32
}

public extension TelegramEngine.Messages {
    func profDropLocal(ids: [EngineMessage.Id]) -> Signal<Void, NoError> {
        let account = self.account
        return account.postbox.transaction { transaction -> Void in
            _internal_deleteMessages(transaction: transaction, mediaBox: account.postbox.mediaBox, ids: ids)
        }
    }

    func profMoiPage(peerId: EnginePeer.Id, offsetId: Int32, limit: Int32) -> Signal<ProfMoiPage?, NoError> {
        let account = self.account
        return account.postbox.transaction { transaction -> Api.InputPeer? in
            return transaction.getPeer(peerId).flatMap(apiInputPeer)
        }
        |> mapToSignal { inputPeer -> Signal<ProfMoiPage?, NoError> in
            guard let inputPeer else {
                return .single(nil)
            }
            return account.network.request(Api.functions.messages.search(flags: 1 << 0, peer: inputPeer, q: "", fromId: .inputPeerSelf, savedPeerId: nil, savedReaction: nil, topMsgId: nil, filter: .inputMessagesFilterEmpty, minDate: 0, maxDate: Int32.max - 1, offsetId: offsetId, addOffset: 0, limit: limit, maxId: Int32.max - 1, minId: 0, hash: 0))
            |> map(Optional.init)
            |> `catch` { _ -> Signal<Api.messages.Messages?, NoError> in
                return .single(nil)
            }
            |> map { result -> ProfMoiPage? in
                guard let result else {
                    return nil
                }
                let messages: [Api.Message]
                let count: Int32
                switch result {
                case let .channelMessages(d):
                    (messages, count) = (d.messages, d.count)
                case let .messages(d):
                    (messages, count) = (d.messages, Int32(d.messages.count))
                case let .messagesSlice(d):
                    (messages, count) = (d.messages, d.count)
                case let .messagesNotModified(d):
                    (messages, count) = ([], d.count)
                }
                var ids: [EngineMessage.Id] = []
                var lowest: Int32 = 0
                for message in messages {
                    let raw = message.rawId
                    if lowest == 0 || raw < lowest {
                        lowest = raw
                    }
                    if case .messageService = message {
                        continue
                    }
                    if let id = message.id(), id.peerId == peerId, id.namespace == Namespaces.Message.Cloud {
                        ids.append(id)
                    }
                }
                return ProfMoiPage(total: Int(max(0, count)), ids: ids, lowestId: lowest)
            }
        }
    }
}
