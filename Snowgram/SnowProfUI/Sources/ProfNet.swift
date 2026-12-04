import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import SnowProf

private let lock = NSLock()
private var joinAsked = Set<String>()
private var otvetRunning = Set<String>()

public func profLoadJoinDate(context: AccountContext, chat: EnginePeer.Id) {
    let acc = context.account.peerId.toInt64()
    let key = "\(acc):\(chat.toInt64())"
    lock.lock()
    let inserted = joinAsked.insert(key).inserted
    lock.unlock()
    if !inserted { return }
    let _ = (context.engine.peers.fetchChannelParticipant(peerId: chat, participantId: context.account.peerId)
    |> deliverOnMainQueue).startStandalone(next: { participant in
        guard let participant else {
            Queue.mainQueue().after(30.0) {
                lock.lock()
                joinAsked.remove(key)
                lock.unlock()
            }
            return
        }
        if case let .member(_, invitedAt, _, _, _, _) = participant, invitedAt > 0 {
            ProfDaty.set(acc: acc, chat: chat.toInt64(), invitedAt)
            ProfEpoch.bump()
        }
    })
}

public func profLoadOtvet(context: AccountContext, peer: EnginePeer.Id) {
    let acc = context.account.peerId.toInt64()
    let key = "\(acc):\(peer.toInt64())"
    lock.lock()
    let inserted = otvetRunning.insert(key).inserted
    lock.unlock()
    if !inserted { return }
    let _ = (context.engine.messages.profOtvetMsgs(peerId: peer)
    |> map { ProfOtvet.stats($0) }
    |> deliverOnMainQueue).startStandalone(next: { stats in
        let changed = ProfOtvet.remember(acc: acc, peer: peer.toInt64(), stats)
        lock.lock()
        otvetRunning.remove(key)
        lock.unlock()
        if changed { ProfEpoch.bump() }
    })
}

private var avaRunning = false

public func profDeleteAvatars(context: AccountContext, completion: @escaping (Int, Bool) -> Void) {
    if avaRunning { return }
    avaRunning = true
    let _ = (avaRound(context: context, round: 0, removed: 0, previous: nil)
    |> deliverOnMainQueue).startStandalone(next: { removed, ok in
        avaRunning = false
        completion(removed, ok)
    })
}

private func avaRound(context: AccountContext, round: Int, removed: Int, previous: Set<Int64>?) -> Signal<(Int, Bool), NoError> {
    return context.engine.peers.requestPeerPhotos(peerId: context.account.peerId)
    |> take(1)
    |> mapToSignal { photos -> Signal<(Int, Bool), NoError> in
        let refs = photos.compactMap { $0.reference }
        let ids = Set(photos.map { $0.image.imageId.id })
        let total = removed + (previous.map { $0.subtracting(ids).count } ?? 0)
        if refs.isEmpty {
            if previous != nil {
                return .single((total, true))
            }
            return context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))
            |> map { peer in (total, peer?.largeProfileImage == nil) }
        }
        if previous == ids || round >= 30 {
            return .single((total, false))
        }
        let signals: [Signal<Void, NoError>] = refs.map { ref in
            (context.engine.accountData.removeAccountPhoto(reference: ref) |> then(.single(Void())))
            |> takeLast
            |> map { _ in Void() }
        }
        return combineLatest(signals)
        |> take(1)
        |> mapToSignal { _ in avaRound(context: context, round: round + 1, removed: total, previous: ids) }
    }
}
