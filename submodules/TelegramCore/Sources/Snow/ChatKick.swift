import Foundation
import Postbox
import SnowSettings

public func kickKept(_ peer: Peer?) -> Bool {
    if let channel = peer as? TelegramChannel {
        if channel.participationStatus != .kicked || channel.flags.contains(.isMonoforum) {
            return false
        }
    } else if let group = peer as? TelegramGroup {
        if group.membership != .Removed || group.flags.contains(.deactivated) || group.title.isEmpty {
            return false
        }
    } else {
        return false
    }
    return SnowSettings.shared.udlBan
}

func kickKeptPeer(previous: Peer?, updated: Peer) -> Peer {
    if !kickKept(updated) {
        return updated
    }
    if let c = updated as? TelegramChannel, let prev = previous as? TelegramChannel {
        if !c.photo.isEmpty || prev.photo.isEmpty {
            return updated
        }
        return TelegramChannel(id: c.id, accessHash: c.accessHash, title: c.title, username: c.username, photo: prev.photo, creationDate: c.creationDate, version: c.version, participationStatus: c.participationStatus, info: c.info, flags: c.flags, restrictionInfo: c.restrictionInfo, adminRights: c.adminRights, bannedRights: c.bannedRights, defaultBannedRights: c.defaultBannedRights, usernames: c.usernames, storiesHidden: c.storiesHidden, nameColor: c.nameColor, backgroundEmojiId: c.backgroundEmojiId, profileColor: c.profileColor, profileBackgroundEmojiId: c.profileBackgroundEmojiId, emojiStatus: c.emojiStatus, approximateBoostLevel: c.approximateBoostLevel, subscriptionUntilDate: c.subscriptionUntilDate, verificationIconFileId: c.verificationIconFileId, sendPaidMessageStars: c.sendPaidMessageStars, linkedMonoforumId: c.linkedMonoforumId, linkedCommunityId: c.linkedCommunityId)
    }
    if let g = updated as? TelegramGroup, let prev = previous as? TelegramGroup {
        let photo = g.photo.isEmpty ? prev.photo : g.photo
        let count = g.participantCount == 0 ? prev.participantCount : g.participantCount
        if photo.isEmpty == g.photo.isEmpty && count == g.participantCount {
            return updated
        }
        return TelegramGroup(id: g.id, title: g.title, photo: photo, participantCount: count, role: g.role, membership: g.membership, flags: g.flags, defaultBannedRights: g.defaultBannedRights, migrationReference: g.migrationReference, creationDate: g.creationDate, version: g.version)
    }
    return updated
}

func profKeptPhoto(_ user: TelegramUser, previous: TelegramUser?, accountPeerId: PeerId) -> TelegramUser {
    guard SnowSettings.shared.udlAva, user.id != accountPeerId, user.photo.isEmpty, let previous, !previous.photo.isEmpty else {
        return user
    }
    return user.withUpdatedPhoto(previous.photo)
}
