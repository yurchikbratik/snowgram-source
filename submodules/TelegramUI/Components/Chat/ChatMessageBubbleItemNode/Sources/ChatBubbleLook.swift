import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramCore
import TelegramPresentationData
import ChatMessageBackground
import ChatMessageItem
import ChatMessageItemView
import SnowSettings
import SnowUdlUI

private func toMeOrReply(_ message: EngineRawMessage, acc: EnginePeer.Id) -> Bool {
    for attribute in message.attributes {
        if attribute is ConsumablePersonalMentionMessageAttribute { return true }
        if let reply = attribute as? ReplyMessageAttribute, let replied = message.associatedMessages[reply.messageId], !replied.effectivelyIncoming(acc) {
            return true
        }
    }
    return false
}

final class ChatBubbleLook {
    private var tintLayer: CALayer?
    private var maskLayer: CALayer?
    private var maskImage: UIImage?
    private let fade = UdlFade()

    func update(item: ChatMessageItem, incoming: Bool, backgroundFrame: CGRect, backgroundNode: ChatMessageBackground, backgroundType: ChatMessageBackgroundType, graphics: PrincipalThemeEssentialGraphics, contentNode: ASDisplayNode) {
        let message = item.content.firstMessage
        fade.update(message: message, isPreview: item.presentationData.isPreview, node: contentNode)

        let bubbleless = item.bubbleStyle.isBubbleless
        var tint: UIColor?
        if !item.presentationData.isPreview {
            if !incoming {
                if !bubbleless && SnowSettings.shared.darkenOutgoing { tint = UIColor(white: 0.0, alpha: 0.2) }
            } else if SnowSettings.shared.hlMentions && toMeOrReply(message, acc: item.context.account.peerId) {
                tint = UIColor(red: 46.0 / 255.0, green: 166.0 / 255.0, blue: 1.0, alpha: 0.2)
            }
        }

        let mask = bubbleless ? nil : bubbleMaskForType(backgroundType, graphics: graphics)
        guard let tint, bubbleless || mask != nil else {
            if let layer = tintLayer {
                tintLayer = nil
                maskLayer = nil
                maskImage = nil
                layer.removeFromSuperlayer()
            }
            return
        }

        let layer: CALayer
        if let current = tintLayer {
            layer = current
        } else {
            layer = CALayer()
            layer.actions = ["position": NSNull(), "bounds": NSNull(), "backgroundColor": NSNull(), "mask": NSNull()]
            tintLayer = layer
        }
        if layer.superlayer !== contentNode.layer {
            if backgroundNode.layer.superlayer === contentNode.layer {
                contentNode.layer.insertSublayer(layer, above: backgroundNode.layer)
            } else {
                return
            }
        }

        layer.backgroundColor = tint.cgColor
        if let mask, let cgImage = mask.cgImage {
            let ml: CALayer
            if let current = maskLayer {
                ml = current
            } else {
                ml = CALayer()
                ml.actions = ["position": NSNull(), "bounds": NSNull(), "contents": NSNull(), "contentsCenter": NSNull()]
                maskLayer = ml
            }
            if maskImage !== mask {
                maskImage = mask
                let size = mask.size
                let caps = mask.capInsets
                ml.contents = cgImage
                ml.contentsScale = mask.scale
                if size.width > 0.0 && size.height > 0.0 {
                    ml.contentsCenter = CGRect(x: caps.left / size.width, y: caps.top / size.height, width: max(0.0, size.width - caps.left - caps.right) / size.width, height: max(0.0, size.height - caps.top - caps.bottom) / size.height)
                }
            }
            layer.frame = backgroundFrame.insetBy(dx: -1.0, dy: -1.0)
            ml.frame = CGRect(origin: CGPoint(), size: layer.bounds.size)
            if layer.mask !== ml { layer.mask = ml }
        } else {
            let band = CGRect(x: 0.0, y: backgroundFrame.minY, width: max(contentNode.bounds.width, backgroundFrame.maxX), height: backgroundFrame.height)
            layer.mask = nil
            maskLayer = nil
            maskImage = nil
            layer.frame = band
        }
    }
}
