import Foundation
import Postbox
import SnowSettings
import SnowUved

private func uvedIsGroup(_ message: Message) -> Bool {
    let peerId = message.id.peerId
    if peerId.namespace == Namespaces.Peer.CloudGroup { return true }
    if peerId.namespace == Namespaces.Peer.CloudChannel, let channel = message.peers[peerId] as? TelegramChannel, case .group = channel.info { return true }
    return false
}

private func uvedHasLink(_ message: Message) -> Bool {
    guard let attribute = message.textEntitiesAttribute else { return false }
    return attribute.entities.contains { entity in
        switch entity.type {
        case .Url, .TextUrl: return true
        default: return false
        }
    }
}

public func uvedHidesMessage(_ message: Message) -> Bool {
    let s = SnowSettings.shared
    for media in message.media {
        guard let action = media as? TelegramMediaAction else { continue }
        switch action.action {
        case .giftPremium, .giftCode, .giftStars, .prizeStars, .starGift, .starGiftUnique, .giftTon, .starGiftPurchaseOffer, .starGiftPurchaseOfferDeclined:
            return s.hideGifts
        case .addedMembers, .removedMembers, .joinedByLink, .joinedByRequest:
            return s.hideServiceJoin && uvedIsGroup(message)
        case .pinnedMessageUpdated:
            return s.hideServicePin && uvedIsGroup(message)
        case .photoUpdated, .titleUpdated:
            return s.hideServicePhoto && uvedIsGroup(message)
        default:
            return false
        }
    }
    if !message.flags.contains(.Incoming) { return false }
    if let author = message.author, author is TelegramUser || author.id != message.id.peerId, Uved.authorHidden(author.id.toInt64()) {
        return true
    }
    if !message.text.isEmpty {
        if Uved.textHidden(message.text) { return true }
        if s.fltrLinks && uvedIsGroup(message) && uvedHasLink(message) { return true }
    }
    return false
}
