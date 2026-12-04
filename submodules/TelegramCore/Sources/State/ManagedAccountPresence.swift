import Foundation
internal import TelegramApi
import Postbox
import SwiftSignalKit
import MtProtoKit
import SnowPrz
import SnowSettings

private typealias SignalKitTimer = SwiftSignalKit.Timer


private final class AccountPresenceManagerImpl {
    private let queue: Queue
    private let network: Network
    let isPerformingUpdate = ValuePromise<Bool>(false, ignoreRepeated: true)
    
    private var shouldKeepOnlinePresenceDisposable: Disposable?
    private let currentRequestDisposable = MetaDisposable()
    private var onlineTimer: SignalKitTimer?
    
    private var wasOnline: Bool = false
    private var lastForeground = false
    private var snowObserver: Int?
    private var snowHiddenOffline = false
    private var snowCall: NSObjectProtocol?
    
    init(queue: Queue, shouldKeepOnlinePresence: Signal<Bool, NoError>, network: Network) {
        self.queue = queue
        self.network = network
        
        self.shouldKeepOnlinePresenceDisposable = (shouldKeepOnlinePresence
        |> distinctUntilChanged
        |> deliverOn(self.queue)).start(next: { [weak self] value in
            guard let `self` = self else {
                return
            }
            self.lastForeground = value
            self.reevaluate()
        })
        self.snowObserver = SnowSettings.shared.observe { [weak self] key in
            if !Prz.affectsPresence(key) { return }
            queue.async {
                guard let self = self else { return }
                self.reevaluate()
                self.updatePresence(self.wasOnline)
            }
        }
        self.snowCall = NotificationCenter.default.addObserver(forName: Prz.callNotification, object: nil, queue: nil, using: { [weak self] _ in
            queue.async {
                guard let self = self else { return }
                self.reevaluate()
                self.updatePresence(self.wasOnline)
            }
        })
    }
    
    deinit {
        assert(self.queue.isCurrent())
        self.shouldKeepOnlinePresenceDisposable?.dispose()
        self.currentRequestDisposable.dispose()
        self.onlineTimer?.invalidate()
        if let snowObserver = self.snowObserver { SnowSettings.shared.stopObserving(snowObserver) }
        if let snowCall = self.snowCall { NotificationCenter.default.removeObserver(snowCall) }
    }
    
    private func reevaluate() {
        var value = self.lastForeground
        if let forced = Prz.forcedOnline() { value = forced }
        if self.wasOnline != value {
            self.wasOnline = value
            self.updatePresence(value)
        }
    }
    
    private func updatePresence(_ isOnline: Bool) {
        if isOnline && Prz.hidesOnline {
            self.onlineTimer?.invalidate()
            let timer = SignalKitTimer(timeout: 60.0, repeat: false, completion: { [weak self] in
                guard let strongSelf = self else { return }
                strongSelf.updatePresence(strongSelf.wasOnline)
            }, queue: self.queue)
            self.onlineTimer = timer
            timer.start()
            if self.snowHiddenOffline { return }
            self.snowHiddenOffline = true
            self.sendPresenceRequest(self.network.request(Api.functions.account.updateStatus(offline: .boolTrue)))
            return
        }
        self.snowHiddenOffline = false
        let request: Signal<Api.Bool, MTRpcError>
        if isOnline {
            let timer = SignalKitTimer(timeout: 30.0, repeat: false, completion: { [weak self] in
                guard let strongSelf = self else {
                    return
                }
                let before = strongSelf.wasOnline
                strongSelf.reevaluate()
                if before == strongSelf.wasOnline && strongSelf.wasOnline {
                    strongSelf.updatePresence(true)
                }
            }, queue: self.queue)
            self.onlineTimer?.invalidate()
            self.onlineTimer = timer
            timer.start()
            request = self.network.request(Api.functions.account.updateStatus(offline: .boolFalse))
        } else {
            self.onlineTimer?.invalidate()
            self.onlineTimer = nil
            if SnowSettings.shared.randomOnline {
                let timer = SignalKitTimer(timeout: 30.0, repeat: false, completion: { [weak self] in self?.reevaluate() }, queue: self.queue)
                self.onlineTimer = timer
                timer.start()
            }
            request = self.network.request(Api.functions.account.updateStatus(offline: .boolTrue))
        }
        self.sendPresenceRequest(request)
    }
    
    private func sendPresenceRequest(_ request: Signal<Api.Bool, MTRpcError>) {
        self.isPerformingUpdate.set(true)
        self.currentRequestDisposable.set((request
        |> `catch` { _ -> Signal<Api.Bool, NoError> in
            return .single(.boolFalse)
        }
        |> deliverOn(self.queue)).start(completed: { [weak self] in
            guard let strongSelf = self else {
                return
            }
            strongSelf.isPerformingUpdate.set(false)
        }))
    }
}

final class AccountPresenceManager {
    private let queue = Queue()
    private let impl: QueueLocalObject<AccountPresenceManagerImpl>
    
    init(shouldKeepOnlinePresence: Signal<Bool, NoError>, network: Network) {
        let queue = self.queue
        self.impl = QueueLocalObject(queue: self.queue, generate: {
            return AccountPresenceManagerImpl(queue: queue, shouldKeepOnlinePresence: shouldKeepOnlinePresence, network: network)
        })
    }
    
    func isPerformingUpdate() -> Signal<Bool, NoError> {
        return Signal { subscriber in
            let disposable = MetaDisposable()
            self.impl.with { impl in
                disposable.set(impl.isPerformingUpdate.get().start(next: { value in
                    subscriber.putNext(value)
                }))
            }
            return disposable
        }
    }
}
