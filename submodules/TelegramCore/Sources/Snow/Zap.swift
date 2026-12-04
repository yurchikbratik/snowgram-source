import Foundation
import Postbox
import SnowSettings

public enum ZapAction {
    case copy
    case forward
    case saveGif
    case capture
}

public func zapAllows(_ action: ZapAction) -> Bool {
    let s = SnowSettings.shared
    switch action {
    case .copy: return s.zapCopy
    case .forward: return s.zapForward
    case .saveGif: return s.zapGif
    case .capture: return s.zapCapture || s.zapCopy
    }
}

public func zapApplies(_ isProtected: Bool, _ action: ZapAction) -> Bool {
    return isProtected && !zapAllows(action)
}

public func zapViewOnceCapture() -> Bool {
    return SnowSettings.shared.odnRepeat || SnowSettings.shared.zapCapture
}

public func zapForwardableViewOnce(_ message: Message) -> Bool {
    if !SnowSettings.shared.odnForward { return false }
    if !message.flags.contains(.Incoming) || message.id.namespace != Namespaces.Message.Cloud || message.id.peerId.namespace != Namespaces.Peer.CloudUser {
        return false
    }
    guard let timeout = message.minAutoremoveOrClearTimeout, timeout == viewOnceTimeout else { return false }
    return message.media.contains { media in
        guard let file = media as? TelegramMediaFile else { return false }
        return file.isVoice || file.isInstantVideo
    }
}

func zapViewOnceCopy(mediaBox: MediaBox, message: Message) -> Media? {
    for media in message.media {
        guard let file = media as? TelegramMediaFile else { continue }
        guard let path = mediaBox.completedResourcePath(file.resource), let data = try? Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe), !data.isEmpty else {
            return nil
        }
        let randomId = Int64.random(in: Int64.min ... Int64.max)
        let resource = LocalFileMediaResource(fileId: randomId)
        mediaBox.storeResourceData(resource.id, data: data, synchronous: true)
        return TelegramMediaFile(fileId: MediaId(namespace: Namespaces.Media.LocalFile, id: randomId), partialReference: nil, resource: resource, previewRepresentations: file.previewRepresentations, videoThumbnails: file.videoThumbnails, immediateThumbnailData: file.immediateThumbnailData, mimeType: file.mimeType, size: Int64(data.count), attributes: file.attributes, alternativeRepresentations: [])
    }
    return nil
}

public extension Message {
    func isCopyProtected(for action: ZapAction) -> Bool {
        return self.isCopyProtected() && !zapAllows(action)
    }
}

public extension Peer {
    func isCopyProtectionEnabled(for action: ZapAction) -> Bool {
        return self.isCopyProtectionEnabled && !zapAllows(action)
    }
}
