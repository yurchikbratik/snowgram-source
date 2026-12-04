import Foundation
import Postbox
import SwiftSignalKit
import SnowChat

private final class Kursory {
    var byPeer: [Int64: (since: Int32, index: MessageIndex)] = [:]
}

func managedAvtoudl(postbox: Postbox, stateManager: AccountStateManager) -> Signal<Never, NoError> {
    return Signal { _ in
        let acc = stateManager.accountPeerId.toInt64()
        let kursory = Kursory()
        // raz v 20 sek
        let timer = SwiftSignalKit.Timer(timeout: 20.0, repeat: true, completion: {
            let rules = Avtoudl.rules(acc: acc)
            if rules.isEmpty {
                return
            }
            let _ = (postbox.transaction { transaction -> Void in
                let now = Int(Date().timeIntervalSince1970)
                let active = Set(rules.map(\.peerId))
                for peer in Array(kursory.byPeer.keys) where !active.contains(peer) {
                    kursory.byPeer[peer] = nil
                }
                for rule in rules {
                    let peerId = PeerId(rule.peerId)
                    if rule.accountId == nil {
                        if transaction.getPeer(peerId) == nil || !Avtoudl.claim(acc: acc, peer: rule.peerId) {
                            continue
                        }
                    }
                    let namespace = Namespaces.Message.Cloud
                    var from: MessageIndex
                    var includeFrom: Bool
                    if let k = kursory.byPeer[rule.peerId], k.since == rule.since {
                        from = k.index
                        includeFrom = false
                    } else {
                        from = MessageIndex(id: MessageId(peerId: peerId, namespace: namespace, id: 0), timestamp: rule.since)
                        includeFrom = true
                    }
                    let due = Int32(clamping: now - rule.seconds)
                    if due < rule.since {
                        continue
                    }
                    let to = MessageIndex.upperBound(peerId: peerId, timestamp: due, namespace: namespace)
                    var ids: [MessageId] = []
                    var remaining = 300
                    while remaining > 0 && from < to {
                        let limit = min(100, remaining)
                        let messages = transaction.getMessages(peerId: peerId, namespace: namespace, from: from, includeFrom: includeFrom, to: to, limit: limit)
                        guard let last = messages.last else {
                            break
                        }
                        for m in messages where !m.flags.contains(.Incoming) && m.udlDeletedAt == nil && m.timestamp >= rule.since && m.timestamp <= due {
                            ids.append(m.id)
                        }
                        remaining -= messages.count
                        from = last.index
                        includeFrom = false
                        if messages.count < limit {
                            break
                        }
                    }
                    if !includeFrom {
                        kursory.byPeer[rule.peerId] = (rule.since, from)
                    }
                    if !ids.isEmpty {
                        deleteMessagesInteractively(transaction: transaction, stateManager: stateManager, postbox: postbox, messageIds: ids, type: .forEveryone, removeIfPossiblyDelivered: false)
                    }
                }
            }).startStandalone()
        }, queue: Queue.concurrentDefaultQueue())
        timer.start()
        return ActionDisposable {
            timer.invalidate()
        }
    }
}
