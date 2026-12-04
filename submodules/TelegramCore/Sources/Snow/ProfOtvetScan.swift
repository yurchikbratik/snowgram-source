import Foundation
import SwiftSignalKit
import Postbox
import SnowProf

private final class ProfOtvetScan {
    private let postbox: Postbox
    private let peerId: PeerId
    private let limit: Int
    private var msgs: [ProfOtvetMsg] = []
    private var holes = IndexSet()
    private var newerId: Int32?
    private var scanned = 0

    init(postbox: Postbox, peerId: PeerId, limit: Int) {
        self.postbox = postbox
        self.peerId = peerId
        self.limit = limit
    }

    func step(from index: MessageIndex, first: Bool) -> Signal<[ProfOtvetMsg], NoError> {
        return postbox.transaction { transaction -> MessageIndex? in
            if first {
                self.holes = transaction.getHoles(peerId: self.peerId, namespace: Namespaces.Message.Cloud)
            }
            return transaction.profScanTimes(peerId: self.peerId, namespace: Namespaces.Message.Cloud, from: index, limit: min(2500, self.limit - self.scanned), { index, incoming, media in
                self.add(index, incoming, media)
            })
        }
        |> mapToSignal { next -> Signal<[ProfOtvetMsg], NoError> in
            if let next, self.scanned < self.limit {
                return self.step(from: next, first: false)
            }
            return .single(Array(self.msgs.reversed()))
        }
    }

    private func add(_ index: MessageIndex, _ incoming: Bool, _ media: [Media]) {
        scanned += 1
        let id = index.id.id
        if let newerId, !msgs.isEmpty {
            let lower = Int(min(id, newerId)) + 1
            let upper = Int(max(id, newerId))
            if lower < upper && holes.intersects(integersIn: lower ..< upper) {
                msgs[msgs.count - 1].afterGap = true
            }
        }
        newerId = id
        if media.contains(where: { $0 is TelegramMediaAction }) {
            return
        }
        msgs.append(ProfOtvetMsg(timestamp: index.timestamp, incoming: incoming, afterGap: false))
    }
}

public extension TelegramEngine.Messages {
    func profOtvetMsgs(peerId: EnginePeer.Id, limit: Int = 20000) -> Signal<[ProfOtvetMsg], NoError> {
        let scan = ProfOtvetScan(postbox: self.account.postbox, peerId: peerId, limit: limit)
        return scan.step(from: MessageIndex.upperBound(peerId: peerId, namespace: Namespaces.Message.Cloud), first: true)
    }
}
