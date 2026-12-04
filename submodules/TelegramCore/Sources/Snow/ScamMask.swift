/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import Postbox
import SnowSettings
import SnowZashita

public func scamHit(_ message: Message) -> Bool {
    var targets: [String] = []
    if let attribute = message.textEntitiesAttribute {
        for entity in attribute.entities {
            if case let .TextUrl(url) = entity.type {
                targets.append(url)
            }
        }
    }
    for attribute in message.attributes {
        if let markup = attribute as? ReplyMarkupMessageAttribute {
            for row in markup.rows {
                for button in row.buttons {
                    switch button.action {
                    case let .url(url):
                        targets.append(url)
                    case let .urlAuth(url, _):
                        targets.append(url)
                    case let .openWebView(url, _):
                        targets.append(url)
                    default:
                        break
                    }
                }
            }
        }
    }
    var text = message.text
    for media in message.media {
        if let webpage = media as? TelegramMediaWebpage, case let .Loaded(content) = webpage.content {
            targets.append(content.url)
            targets.append(content.displayUrl)
            if let embedUrl = content.embedUrl {
                targets.append(embedUrl)
            }
            for part in [content.title, content.text, content.author, content.websiteName] {
                if let part = part, !part.isEmpty {
                    text.append("\n")
                    text.append(part)
                }
            }
        }
    }
    if text.isEmpty && targets.isEmpty {
        return false
    }
    return Scam.hits(text, targets: targets)
}

private final class ScamHitCache {
    static let shared = ScamHitCache()

    private let lock = NSLock()
    private var hits: [Int64: [MessageId: (signature: Int, hit: Bool)]] = [:]
    private var count = 0

    func cachedHit(_ message: Message, accountId: Int64, compute: () -> Bool) -> Bool {
        var hasher = Hasher()
        hasher.combine(message.text)
        hasher.combine(message.stableVersion)
        hasher.combine(message.attributes.count)
        hasher.combine(message.media.count)
        let signature = hasher.finalize()
        self.lock.lock()
        if let value = self.hits[accountId]?[message.id], value.signature == signature {
            self.lock.unlock()
            return value.hit
        }
        self.lock.unlock()
        let hit = compute()
        self.lock.lock()
        if self.count > 6000 {
            self.hits.removeAll()
            self.count = 0
        }
        if self.hits[accountId, default: [:]].updateValue((signature, hit), forKey: message.id) == nil {
            self.count += 1
        }
        self.lock.unlock()
        return hit
    }
}

private func scamMaskApplies(_ message: Message, accountId: Int64) -> Bool {
    if !SnowSettings.shared.fltrScam {
        return false
    }
    if !message.flags.contains(.Incoming) {
        return false
    }
    for media in message.media where media is TelegramMediaAction {
        return false
    }
    return ScamHitCache.shared.cachedHit(message, accountId: accountId, compute: {
        return scamHit(message)
    })
}

public func scamMasked(_ message: Message, accountPeerId: PeerId, ignoreReveal: Bool = false) -> Message {
    let accountId = accountPeerId.toInt64()
    if !scamMaskApplies(message, accountId: accountId) {
        return message
    }
    if !ignoreReveal && ScamReveals.shared.isRevealed(acc: accountId, peer: message.id.peerId.toInt64(), namespace: message.id.namespace, id: message.id.id) {
        return message
    }
    let text = ScamMask.placeholder
    var attributes: [MessageAttribute] = message.attributes.filter { attribute in
        return !(attribute is TextEntitiesMessageAttribute) && !(attribute is ReplyMarkupMessageAttribute) && !(attribute is TranslationMessageAttribute)
    }
    attributes.append(TextEntitiesMessageAttribute(entities: [MessageTextEntity(range: 0 ..< (text as NSString).length, type: .Italic)]))
    if !ignoreReveal {
        let button = ReplyMarkupButton(title: ScamMask.revealTitle, titleWhenForwarded: nil, action: .callback(requiresPassword: false, data: MemoryBuffer(data: Data(ScamMask.revealData.utf8))), style: nil)
        attributes.append(ReplyMarkupMessageAttribute(rows: [ReplyMarkupRow(buttons: [button])], flags: [.inline], placeholder: nil))
    }
    let media = message.media.filter { !($0 is TelegramMediaWebpage) }
    return message.withUpdatedText(text).withUpdatedMedia(media).withUpdatedAttributes(attributes).withUpdatedStableVersion(stableVersion: message.stableVersion &+ 0x4000_0000)
}
