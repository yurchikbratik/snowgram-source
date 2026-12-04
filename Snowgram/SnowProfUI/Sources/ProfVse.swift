import Foundation
import UIKit
import Display
import Postbox
import SwiftSignalKit
import TelegramCore
import AccountContext
import SaveToCameraRoll
import SnowProf
import SnowStrings

public enum ProfVseKind {
    case media, files, links, music, voice

    var title: String {
        switch self {
        case .media: return L("chat.media")
        case .files: return L("chat.files")
        case .links: return L("chat.links")
        case .music: return L("udl.music")
        case .voice: return L("chat.voiceMessages")
        }
    }
}

private func alert(_ window: Window1?, _ title: String, _ message: String, _ actions: [UIAlertAction] = [UIAlertAction(title: "OK", style: .default)]) {
    let a = UIAlertController(title: title, message: message, preferredStyle: .alert)
    actions.forEach { a.addAction($0) }
    window?.presentNative(a)
}

public final class ProfVse {
    private static var sessions: [String: ProfVse] = [:]

    private enum Kind {
        case photo(TelegramMediaImage)
        case video(TelegramMediaFile)
        case file(TelegramMediaFile)
    }

    private struct Item {
        let message: Message
        let kind: Kind
        let name: String
        let folder: String
    }

    private let context: AccountContext
    private let peerId: EnginePeer.Id
    private let threadId: Int64?
    private let kind: ProfVseKind
    private let tags: EngineMessage.Tags
    private let forward: (([EngineMessage.Id]) -> Void)?
    private let key: String

    private var progress: UIAlertController?
    private let collectDisposable = MetaDisposable()
    private var stopped = false
    private var items: [Item] = []
    private var okno: ProfOkno?
    private var itemDisposables: [Int: Disposable] = [:]
    private var timer: SwiftSignalKit.Timer?
    private var saved = 0
    private var folderTitle = ""

    private init(context: AccountContext, peerId: EnginePeer.Id, threadId: Int64?, kind: ProfVseKind, tags: EngineMessage.Tags, forward: (([EngineMessage.Id]) -> Void)?, key: String) {
        self.context = context
        self.peerId = peerId
        self.threadId = threadId
        self.kind = kind
        self.tags = tags
        self.forward = forward
        self.key = key
    }

    public static func run(context: AccountContext, peerId: EnginePeer.Id, threadId: Int64?, kind: ProfVseKind, tags: EngineMessage.Tags, forward: (([EngineMessage.Id]) -> Void)?) {
        let key = "\(forward == nil ? "s" : "f"):\(peerId.toInt64()):\(tags.rawValue)"
        if sessions[key] != nil { return }
        let s = ProfVse(context: context, peerId: peerId, threadId: threadId, kind: kind, tags: tags, forward: forward, key: key)
        sessions[key] = s
        s.begin()
    }

    private var window: Window1? { context.sharedContext.mainWindow }

    private func showProgress(_ message: String) {
        let a = UIAlertController(title: kind.title, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: L("chat.stop"), style: .cancel) { [weak self] _ in
            self?.stop()
        })
        progress = a
        window?.presentNative(a)
    }

    private func finishSession() {
        timer?.invalidate()
        timer = nil
        collectDisposable.dispose()
        itemDisposables.values.forEach { $0.dispose() }
        itemDisposables.removeAll()
        progress?.dismiss(animated: false)
        progress = nil
        ProfVse.sessions[key] = nil
    }

    private func stop() {
        if stopped { return }
        stopped = true
        okno?.abort()
        let total = okno?.totalCount ?? 0
        finishSession()
        if okno != nil {
            alert(window, L("chat.stopped"), L("chat.saved") + " \(saved) / \(total)")
        }
    }

    private func begin() {
        showProgress(L("chat.collectingList") + " 0")
        collectDisposable.set(collect(state: nil, found: [], seen: []).startStandalone(next: { [weak self] messages in
            self?.collected(messages)
        }))
    }

    private func collect(state: SearchMessagesState?, found: [Message], seen: Set<EngineMessage.Id>) -> Signal<[Message], NoError> {
        let location: SearchMessagesLocation = .peer(peerId: peerId, fromId: nil, tags: tags, reactions: nil, threadId: threadId, minDate: nil, maxDate: nil)
        return context.engine.messages.searchMessages(location: location, query: "", state: state, limit: 100)
        |> take(1)
        |> deliverOnMainQueue
        |> mapToSignal { [weak self] result, next -> Signal<[Message], NoError> in
            guard let self, !self.stopped else { return .complete() }
            var all = found
            var seenIds = seen
            var added = 0
            for m in result.messages where seenIds.insert(m.id).inserted {
                all.append(m)
                added += 1
            }
            self.progress?.message = L("chat.collectingList") + " \(all.count)"
            if result.completed || added == 0 || all.count >= 20000 {
                return .single(all)
            }
            return self.collect(state: next, found: all, seen: seenIds)
        }
    }

    private func collected(_ messages: [Message]) {
        if stopped { return }
        let sorted = messages.sorted { $0.timestamp < $1.timestamp || ($0.timestamp == $1.timestamp && $0.id < $1.id) }
        if sorted.isEmpty {
            finishSession()
            alert(window, kind.title, L("chat.nothingHere"))
            return
        }
        if let forward {
            context.engine.messages.ensureMessagesAreLocallyAvailable(messages: sorted.map { EngineMessage($0) })
            finishSession()
            forward(sorted.map { $0.id })
            return
        }
        if case .links = kind {
            finishSession()
            saveLinks(sorted)
            return
        }
        let built = sorted.compactMap { makeItem($0) }
        if built.isEmpty {
            finishSession()
            alert(window, kind.title, L("chat.nothingHere"))
            return
        }
        items = built
        progress?.dismiss(animated: false)
        progress = nil
        alert(window, kind.title, L("chat.saveAll") + " \(built.count)", [
            UIAlertAction(title: L("sess.cancel"), style: .cancel) { [weak self] _ in self?.finishSession() },
            UIAlertAction(title: L("chat.save"), style: .default) { [weak self] _ in self?.startSaving() }
        ])
    }

    private func makeItem(_ message: Message) -> Item? {
        let date = Int64(message.timestamp)
        let id = message.id.id
        for media in message.media {
            if let image = media as? TelegramMediaImage {
                if case .media = kind {
                    return Item(message: message, kind: .photo(image), name: ProfImena.photo(date: date, id: id), folder: "")
                }
            } else if let file = media as? TelegramMediaFile {
                if case .media = kind, file.isVideo || file.mimeType.hasPrefix("video/") {
                    let ext = ProfImena.ext(of: file.fileName)
                    return Item(message: message, kind: .video(file), name: ProfImena.video(date: date, id: id, ext: ext.isEmpty ? ProfImena.ext(mime: file.mimeType) : ext), folder: "")
                }
                let name = file.isVoice || file.isInstantVideo ? ProfImena.voice(date: date, id: id, mime: file.mimeType) : ProfImena.document(file.fileName, id: id, mime: file.mimeType, audio: file.isMusic)
                return Item(message: message, kind: .file(file), name: name, folder: ProfImena.isMusic(file.isMusic || file.isVoice, mime: file.mimeType) ? "Music" : "Files")
            }
        }
        return nil
    }

    private func saveLinks(_ messages: [Message]) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        var seen = Set<String>()
        var text = ""
        var count = 0
        for m in messages {
            var links: [String] = []
            for attribute in m.attributes {
                guard let entities = attribute as? TextEntitiesMessageAttribute else { continue }
                for e in entities.entities {
                    switch e.type {
                    case let .TextUrl(url):
                        links.append(url)
                    case .Url:
                        let ns = m.text as NSString
                        let r = NSRange(location: e.range.lowerBound, length: e.range.count)
                        if r.location >= 0 && r.location + r.length <= ns.length {
                            links.append(ns.substring(with: r))
                        }
                    default:
                        break
                    }
                }
            }
            for media in m.media {
                if let page = media as? TelegramMediaWebpage, case let .Loaded(content) = page.content {
                    links.append(content.url)
                }
            }
            for link in links where seen.insert(link).inserted {
                text += f.string(from: Date(timeIntervalSince1970: TimeInterval(m.timestamp))) + "\t" + link + "\n"
                count += 1
            }
        }
        if count == 0 {
            alert(window, kind.title, L("chat.noLinks"))
            return
        }
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyyMMdd_HHmm"
        let name = "Snowgram_links_\(abs(peerId.toInt64()))_\(stamp.string(from: Date())).txt"
        let ok = (try? text.write(to: ProfVse.folder("").appendingPathComponent(name), atomically: true, encoding: .utf8)) != nil
        alert(window, kind.title, ok ? L("chat.linksSaved") + " \(count)\n" + L("chat.filesSnowgram") + name : L("chat.couldNot"))
    }

    private static func folder(_ sub: String) -> URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Snowgram", isDirectory: true)
        let url = sub.isEmpty ? base : base.appendingPathComponent(sub, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func unique(_ folder: URL, _ name: String) -> URL {
        var url = folder.appendingPathComponent(name)
        let ns = name as NSString
        var n = 1
        while FileManager.default.fileExists(atPath: url.path) && n < 10000 {
            url = folder.appendingPathComponent(ns.pathExtension.isEmpty ? "\(ns.deletingPathExtension) (\(n))" : "\(ns.deletingPathExtension) (\(n)).\(ns.pathExtension)")
            n += 1
        }
        return url
    }

    private var progressText: String {
        L("chat.saved") + " \(okno?.finished ?? 0) / \(okno?.totalCount ?? 0)"
    }

    private func startSaving() {
        okno = ProfOkno(total: items.count, width: 3, attempts: 2, stall: 90.0, retryDelay: 2.5)
        showProgress(progressText)
        collectDisposable.set((context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
        |> take(1)
        |> deliverOnMainQueue).startStandalone(next: { [weak self] peer in
            guard let self else { return }
            self.folderTitle = ProfImena.sanitize(peer?.compactDisplayTitle)
            if self.folderTitle.isEmpty {
                self.folderTitle = "chat_\(abs(self.peerId.toInt64()))"
            }
            self.timer = SwiftSignalKit.Timer(timeout: 1.0, repeat: true, completion: { [weak self] in
                self?.pump()
            }, queue: Queue.mainQueue())
            self.timer?.start()
            self.pump()
        }))
    }

    private func pump() {
        guard let okno, !stopped else { return }
        let now = CFAbsoluteTimeGetCurrent()
        for i in okno.stalled(now: now) {
            itemDisposables[i]?.dispose()
            itemDisposables[i] = nil
            okno.ended(i, ok: false, retryable: true, now: now)
        }
        for i in okno.startable(now: now) {
            startItem(i)
        }
        progress?.message = progressText
        if okno.idle {
            finished()
        }
    }

    private func itemEnded(_ i: Int, ok: Bool, retryable: Bool) {
        guard let okno, !stopped else { return }
        itemDisposables[i] = nil
        okno.ended(i, ok: ok, retryable: retryable, now: CFAbsoluteTimeGetCurrent())
        if ok { saved += 1 }
        pump()
    }

    private func startItem(_ i: Int) {
        let item = items[i]
        let ref = MessageReference(item.message)
        switch item.kind {
        case let .photo(image):
            startGallery(i, .message(message: ref, media: image))
        case let .video(file):
            startGallery(i, .message(message: ref, media: file))
        case let .file(file):
            startFile(i, item, .message(message: ref, media: file))
        }
    }

    private func startGallery(_ i: Int, _ media: AnyMediaReference) {
        var reachedEnd = false
        itemDisposables[i] = (saveToCameraRoll(context: context, userLocation: .peer(peerId), mediaReference: media)
        |> deliverOnMainQueue).startStandalone(next: { [weak self] value in
            if value >= 1.0 { reachedEnd = true }
            self?.okno?.alive(i, now: CFAbsoluteTimeGetCurrent())
        }, completed: { [weak self] in
            self?.itemEnded(i, ok: reachedEnd, retryable: true)
        })
    }

    private func startFile(_ i: Int, _ item: Item, _ media: AnyMediaReference) {
        let target = ProfVse.folder(folderTitle + "/" + item.folder)
        var done = false
        itemDisposables[i] = (fetchMediaData(context: context, userLocation: .peer(peerId), mediaReference: media)
        |> deliverOnMainQueue).startStandalone(next: { [weak self] state, _ in
            guard let self, !done else { return }
            switch state {
            case .progress:
                self.okno?.alive(i, now: CFAbsoluteTimeGetCurrent())
            case let .data(data):
                if data.isComplete {
                    done = true
                    let ok = (try? FileManager.default.copyItem(atPath: data.path, toPath: ProfVse.unique(target, item.name).path)) != nil
                    self.itemEnded(i, ok: ok, retryable: false)
                }
            }
        }, completed: { [weak self] in
            if !done {
                self?.itemEnded(i, ok: false, retryable: true)
            }
        })
    }

    private func finished() {
        guard let okno else { return }
        let toFiles = items.contains { if case .file = $0.kind { return true } else { return false } }
        let ok = okno.succeeded
        let failed = okno.failed
        finishSession()
        var text = L("chat.saved") + " \(ok)"
        if failed != 0 {
            text += "\n" + L("chat.failed") + " \(failed)"
        }
        if toFiles {
            text += "\n" + L("chat.filesFiles")
        }
        alert(window, kind.title, text)
    }
}
