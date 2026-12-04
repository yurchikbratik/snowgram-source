import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import SnowProf

public enum ProfMoiEnd {
    case done, stopped, failed
}

private final class Job {
    private let engine: TelegramEngine
    private let peerId: EnginePeer.Id
    private let disposable = MetaDisposable()
    private var handed = Set<EngineMessage.Id>()
    private var passes = 1
    private var retries = 0
    private var finished = false
    private let onProgress: () -> Void
    private let onFinish: (Int, ProfMoiEnd) -> Void

    let totalBefore: Int
    private(set) var deleted = 0

    init(engine: TelegramEngine, peerId: EnginePeer.Id, total: Int, onProgress: @escaping () -> Void, onFinish: @escaping (Int, ProfMoiEnd) -> Void) {
        self.engine = engine
        self.peerId = peerId
        self.totalBefore = total
        self.onProgress = onProgress
        self.onFinish = onFinish
    }

    deinit {
        disposable.dispose()
    }

    func stop() {
        if finished { return }
        finished = true
        disposable.set(nil)
        onFinish(deleted, .stopped)
    }

    func page(offsetId: Int32) {
        if finished { return }
        disposable.set((engine.messages.profMoiPage(peerId: peerId, offsetId: offsetId, limit: 100)
        |> deliverOnMainQueue).start(next: { [weak self] page in
            guard let self, !self.finished else { return }
            guard let page else {
                if self.retries < 3 {
                    self.retries += 1
                    Queue.mainQueue().after(3.0) { [weak self] in
                        self?.page(offsetId: offsetId)
                    }
                } else {
                    self.finish(failed: true)
                }
                return
            }
            self.retries = 0
            let fresh = page.ids.filter { !self.handed.contains($0) }
            let isLast = page.lowestId == 0 || (offsetId != 0 && page.lowestId >= offsetId)
            if fresh.isEmpty {
                if isLast {
                    self.endOfPass()
                } else {
                    self.page(offsetId: page.lowestId)
                }
                return
            }
            self.handed.formUnion(fresh)
            self.disposable.set((self.engine.messages.deleteMessagesInteractively(messageIds: fresh, type: .forEveryone)
            |> deliverOnMainQueue).start(completed: { [weak self] in
                guard let self, !self.finished else { return }
                self.deleted += fresh.count
                self.onProgress()
                let _ = self.engine.messages.profDropLocal(ids: fresh).startStandalone()
                if isLast {
                    self.endOfPass()
                } else {
                    self.page(offsetId: page.lowestId)
                }
            }))
        }))
    }

    private func endOfPass() {
        disposable.set((engine.messages.profMoiPage(peerId: peerId, offsetId: 0, limit: 100)
        |> deliverOnMainQueue).start(next: { [weak self] page in
            guard let self, !self.finished else { return }
            guard let page else {
                self.finish(failed: true)
                return
            }
            let hasFresh = page.ids.contains { !self.handed.contains($0) }
            if hasFresh && self.passes < 3 {
                self.passes += 1
                self.page(offsetId: 0)
            } else {
                self.finish(failed: hasFresh)
            }
        }))
    }

    private func finish(failed: Bool) {
        if finished { return }
        finished = true
        onFinish(deleted, failed ? .failed : .done)
    }
}

public enum ProfMoi {
    private static var counts: [String: (count: Int, at: Date)] = [:]
    private static var failedAt: [String: Date] = [:]
    private static var asking = Set<String>()
    private static var jobs: [String: Job] = [:]

    private static func key(_ context: AccountContext, _ peerId: EnginePeer.Id) -> String {
        "\(context.account.peerId.toInt64()):\(peerId.toInt64())"
    }

    public static func chatId(_ peer: EnginePeer?) -> EnginePeer.Id? {
        switch peer {
        case let .legacyGroup(group)?:
            if case .Member = group.membership { return group.id }
            return nil
        case let .channel(channel)?:
            guard case .group = channel.info, case .member = channel.participationStatus, !channel.flags.contains(.isMonoforum) else { return nil }
            return channel.id
        default:
            return nil
        }
    }

    public static func count(context: AccountContext, peerId: EnginePeer.Id) -> Int? {
        let k = key(context, peerId)
        let entry = counts[k]
        let stale = entry.map { $0.at.timeIntervalSinceNow < -300.0 } ?? true
        let recentlyFailed = failedAt[k].map { $0.timeIntervalSinceNow > -60.0 } ?? false
        if stale && !recentlyFailed && jobs[k] == nil && !asking.contains(k) {
            asking.insert(k)
            let _ = (context.engine.messages.profMoiPage(peerId: peerId, offsetId: 0, limit: 1)
            |> deliverOnMainQueue).startStandalone(next: { page in
                ProfMoi.asking.remove(k)
                guard let page else {
                    ProfMoi.failedAt[k] = Date()
                    return
                }
                ProfMoi.failedAt[k] = nil
                let previous = ProfMoi.counts[k]?.count
                ProfMoi.counts[k] = (page.total, Date())
                if previous != page.total { ProfEpoch.bump() }
            })
        }
        return entry?.count
    }

    public static func progress(context: AccountContext, peerId: EnginePeer.Id) -> (deleted: Int, total: Int)? {
        guard let job = jobs[key(context, peerId)] else { return nil }
        return (job.deleted, job.totalBefore)
    }

    public static func deleteAll(context: AccountContext, peerId: EnginePeer.Id, completion: @escaping (Int, ProfMoiEnd) -> Void) {
        let k = key(context, peerId)
        if jobs[k] != nil { return }
        let total = counts[k]?.count ?? 0
        let job = Job(engine: context.engine, peerId: peerId, total: total, onProgress: {
            ProfEpoch.bump()
        }, onFinish: { deleted, end in
            ProfMoi.jobs[k] = nil
            ProfMoi.counts[k] = (max(0, total - deleted), Date())
            ProfEpoch.bump()
            Queue.mainQueue().after(20.0) {
                if let e = ProfMoi.counts[k] {
                    ProfMoi.counts[k] = (e.count, Date.distantPast)
                }
                ProfEpoch.bump()
            }
            completion(deleted, end)
        })
        jobs[k] = job
        ProfEpoch.bump()
        job.page(offsetId: 0)
    }

    public static func stop(context: AccountContext, peerId: EnginePeer.Id) {
        jobs[key(context, peerId)]?.stop()
    }
}
