import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import AccountContext
import SnowStrings

public enum ProfMediaSort: Equatable {
    case date
    case size
    case sender

    public static let all: [ProfMediaSort] = [.date, .size, .sender]

    public var title: String {
        switch self {
        case .date: return L("chat.date")
        case .size: return L("chat.size")
        case .sender: return L("chat.sender")
        }
    }
}

public let profMediaSortLimit = 1000
public let profVoiceLimit = 5000
public let profMediaPlaceholders = 24

private let voiceKey = "snowVoiceRounds"

public var profVoiceRounds: Bool {
    get { UserDefaults.standard.bool(forKey: voiceKey) }
    set { UserDefaults.standard.set(newValue, forKey: voiceKey) }
}

public func profVoiceAccepts(_ message: EngineMessage, rounds: Bool) -> Bool {
    for media in message.media {
        if let file = media as? TelegramMediaFile {
            return rounds ? file.isInstantVideo : file.isVoice
        }
    }
    return false
}

public func profMediaProgress(_ state: ProfMediaState) -> String {
    let target = min(max(state.totalCount, state.messages.count), profMediaSortLimit)
    if target == 0 { return L("chat.loading") }
    return L("chat.loading2", min(state.messages.count, target), target)
}

public func profMediaCapped(_ count: Int) -> String {
    return L("chat.latest", count)
}

private func mediaSize(_ message: EngineMessage) -> Int64 {
    var size: Int64 = 0
    for media in message.media {
        if let file = media as? TelegramMediaFile {
            size = max(size, file.size ?? 0)
        } else if let image = media as? TelegramMediaImage, let r = largestImageRepresentation(image.representations) {
            var s = r.resource.size ?? 0
            if s == 0, let p = r.progressiveSizes.last { s = Int64(p) }
            size = max(size, s)
        }
    }
    return size
}

public func profSorted(_ messages: [EngineMessage], sort: ProfMediaSort, strings: PresentationStrings, nameOrder: PresentationPersonNameOrder) -> [EngineMessage] {
    switch sort {
    case .date:
        return messages
    case .size:
        let sizes = messages.map(mediaSize)
        return messages.indices.sorted { l, r in
            if sizes[l] != sizes[r] { return sizes[l] > sizes[r] }
            return messages[l].index > messages[r].index
        }.map { messages[$0] }
    case .sender:
        var ids: [Int64] = []
        var names: [String] = []
        var cache: [EnginePeer.Id: String] = [:]
        for m in messages {
            let sender = m.author ?? m.enginePeers[m.id.peerId]
            let id = sender?.id ?? m.id.peerId
            ids.append(id.toInt64())
            if let n = cache[id] {
                names.append(n)
            } else {
                let n = sender?.displayTitle(strings: strings, displayOrder: nameOrder) ?? ""
                cache[id] = n
                names.append(n)
            }
        }
        return messages.indices.sorted { l, r in
            if ids[l] != ids[r] {
                let c = names[l].localizedCaseInsensitiveCompare(names[r])
                if c != .orderedSame { return c == .orderedAscending }
                return ids[l] < ids[r]
            }
            return messages[l].index > messages[r].index
        }.map { messages[$0] }
    }
}

public struct ProfMediaState {
    public var messages: [EngineMessage]
    public var isLoading: Bool
    public var hasMore: Bool
    public var totalCount: Int
    public var isCapped: Bool
}

public final class ProfMediaWindow {
    public let tags: EngineMessage.Tags

    private let context: AccountContext
    private let peerId: EnginePeer.Id
    private let threadId: Int64?
    private let limit: Int
    private let loadsAll: Bool
    private let accept: (EngineMessage) -> Bool

    private let requestDisposable = MetaDisposable()
    private var localDisposable: Disposable?
    private var deletedDisposable: Disposable?
    private var searchState: SearchMessagesState?
    private var seen = Set<EngineMessage.Id>()
    private var isRequesting = false
    private var didStart = false
    private var isLocal = false
    private var hasServerPage = false
    private var completions: [() -> Void] = []

    public private(set) var state = ProfMediaState(messages: [], isLoading: true, hasMore: true, totalCount: 0, isCapped: false)
    public var stateUpdated: ((ProfMediaState) -> Void)?

    public init(context: AccountContext, peerId: EnginePeer.Id, threadId: Int64?, tags: EngineMessage.Tags, limit: Int, loadsAll: Bool, accept: @escaping (EngineMessage) -> Bool) {
        self.context = context
        self.peerId = peerId
        self.threadId = threadId
        self.tags = tags
        self.limit = limit
        self.loadsAll = loadsAll
        self.accept = accept
    }

    deinit {
        requestDisposable.dispose()
        localDisposable?.dispose()
        deletedDisposable?.dispose()
    }

    private func messages(from list: SparseMessageList.State) -> [EngineMessage] {
        var out: [EngineMessage] = []
        for item in list.items {
            if case let .message(message, _) = item.content {
                let m = EngineMessage(message)
                if accept(m) {
                    out.append(m)
                    if out.count >= limit { break }
                }
            }
        }
        return out.sorted { $0.index > $1.index }
    }

    public func start(cached: Signal<SparseMessageList.State, NoError>?) {
        if didStart { return }
        didStart = true
        deletedDisposable = (context.account.stateManager.deletedMessages
        |> deliverOnMainQueue).start(next: { [weak self] ids in
            self?.removeDeleted(ids)
        })
        if let cached {
            localDisposable = (cached
            |> deliverOnMainQueue).start(next: { [weak self] list in
                guard let self, !self.hasServerPage else { return }
                let messages = self.messages(from: list)
                if messages.isEmpty { return }
                self.state = ProfMediaState(messages: messages, isLoading: true, hasMore: true, totalCount: messages.count, isCapped: false)
                self.stateUpdated?(self.state)
            })
        }
        requestPage()
    }

    public func start(local: Signal<SparseMessageList.State, NoError>) {
        if didStart { return }
        didStart = true
        isLocal = true
        localDisposable = (local
        |> deliverOnMainQueue).start(next: { [weak self] list in
            guard let self else { return }
            let messages = self.messages(from: list)
            self.state = ProfMediaState(messages: messages, isLoading: list.isLoading && messages.isEmpty, hasMore: false, totalCount: messages.count, isCapped: false)
            self.stateUpdated?(self.state)
        })
    }

    public func loadMore(completion: @escaping () -> Void) {
        if isLocal || !state.hasMore {
            completion()
            return
        }
        completions.append(completion)
        if !isRequesting { requestPage() }
    }

    private func requestPage() {
        isRequesting = true
        let location: SearchMessagesLocation = .peer(peerId: peerId, fromId: nil, tags: tags, reactions: nil, threadId: threadId, minDate: nil, maxDate: nil)
        requestDisposable.set((context.engine.messages.searchMessages(location: location, query: "", state: searchState, limit: 100)
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] result, next in
            self?.pageArrived(result, next)
        }))
    }

    private func pageArrived(_ result: SearchMessagesResult, _ next: SearchMessagesState) {
        searchState = next
        var messages: [EngineMessage] = hasServerPage ? state.messages : []
        if !hasServerPage {
            hasServerPage = true
            localDisposable?.dispose()
            localDisposable = nil
        }
        var added = 0
        var accepted = 0
        for message in result.messages where seen.insert(message.id).inserted {
            added += 1
            let m = EngineMessage(message)
            if accept(m) {
                messages.append(m)
                accepted += 1
            }
        }
        messages.sort { $0.index > $1.index }
        let reachedLimit = seen.count >= limit
        let complete = result.completed || added == 0 || reachedLimit
        let continues = !complete && (loadsAll || accepted == 0)
        isRequesting = continues
        state = ProfMediaState(messages: messages, isLoading: continues, hasMore: !complete, totalCount: max(Int(result.totalCount), messages.count), isCapped: reachedLimit && !result.completed)
        stateUpdated?(state)
        if continues {
            requestPage()
            return
        }
        let list = completions
        completions = []
        list.forEach { $0() }
    }

    private func removeDeleted(_ ids: [DeletedMessageId]) {
        var messageIds = Set<EngineMessage.Id>()
        var globalIds = Set<Int32>()
        for id in ids {
            switch id {
            case let .messageId(id): messageIds.insert(id)
            case let .global(id): globalIds.insert(id)
            }
        }
        let left = state.messages.filter { m in
            if messageIds.contains(m.id) { return false }
            if !globalIds.isEmpty && m.id.namespace == Namespaces.Message.Cloud && m.id.peerId.namespace != Namespaces.Peer.CloudChannel && globalIds.contains(m.id.id) { return false }
            return true
        }
        if left.count != state.messages.count {
            state.messages = left
            stateUpdated?(state)
        }
    }
}
