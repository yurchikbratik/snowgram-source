import Foundation
import Postbox
import SnowSettings

func odnKeeps(message: Message, timeout: Int32) -> Bool {
    if message.id.peerId.namespace == Namespaces.Peer.SecretChat || !message.flags.contains(.Incoming) { return false }
    if timeout != viewOnceTimeout && !(timeout > 0 && timeout <= 60 && message.containsSecretMedia) { return false }
    return SnowSettings.shared.odnRepeat
}

public func odnKeeps(_ message: Message) -> Bool {
    guard let timeout = message.minAutoremoveOrClearTimeout else { return false }
    return odnKeeps(message: message, timeout: timeout)
}

func odnKeepMedia(previous: Message, updated: StoreMessage, media: inout [Media], attributes: inout [MessageAttribute]) {
    guard SnowSettings.shared.odnRepeat, previous.flags.contains(.Incoming), previous.id.peerId.namespace != Namespaces.Peer.SecretChat else { return }
    guard updated.media.contains(where: { $0 is TelegramMediaExpiredContent }), !previous.media.isEmpty, !previous.media.contains(where: { $0 is TelegramMediaExpiredContent }) else { return }
    media = previous.media
    let timer = { (a: MessageAttribute) in a is AutoclearTimeoutMessageAttribute || a is AutoremoveTimeoutMessageAttribute }
    if !attributes.contains(where: timer), let t = previous.attributes.first(where: timer) {
        attributes.append(t)
    }
}
