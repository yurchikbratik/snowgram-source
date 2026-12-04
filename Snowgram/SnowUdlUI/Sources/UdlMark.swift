import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import TextFormat
import AnimationCache
import MultiAnimationRenderer
import EmojiTextAttachmentView
import SnowSettings
import SnowUdl

public enum UdlMark {
    public typealias Mark = (emojiId: Int64, count: String?)

    public static let marker = "\u{2063}"
    public static let forwardMarker = "\u{2064}"
    public static let forwardEmoji: Int64 = 5985513853029453573

    private static let countName = "udlMarkCount"
    private static let idKey = "udlMarkEmojiId"

    public static func strip(_ text: inout String) -> Mark? {
        let all = text.unicodeScalars
        var index = all.startIndex
        if index != all.endIndex && all[index].value == 0x2060 {
            index = all.index(after: index)
        }
        guard index != all.endIndex else { return nil }
        let emojiId: Int64
        var count: String?
        var rest = all.index(after: index)
        switch all[index].value {
        case 0x2063:
            emojiId = Udl.emojiId
        case 0x2064:
            emojiId = forwardEmoji
            if let close = all[rest...].firstIndex(where: { $0.value == 0x2064 }) {
                count = String(String.UnicodeScalarView(all[rest ..< close]))
                rest = all.index(after: close)
            }
        default:
            return nil
        }
        var result = String.UnicodeScalarView()
        result.append(contentsOf: all[all.startIndex ..< index])
        result.append(contentsOf: all[rest...])
        text = String(result)
        return (emojiId, count)
    }

    public static func side(font: UIFont) -> CGFloat {
        floorToScreenPixels(font.pointSize * 24.0 / 17.0)
    }

    private static func countWidth(_ count: String?, font: UIFont) -> CGFloat {
        guard let count, !count.isEmpty else { return 0.0 }
        return ceil((count as NSString).size(withAttributes: [.font: font]).width) + max(3.0, floorToScreenPixels(font.pointSize * 0.3))
    }

    public static func advance(font: UIFont, count: String? = nil) -> CGFloat {
        side(font: font) + max(2.0, floorToScreenPixels(font.pointSize * 0.27)) + countWidth(count, font: font)
    }

    public static func frame(textFrame: CGRect, font: UIFont, count: String? = nil) -> CGRect {
        let box = side(font: font)
        let line = textFrame.height > 0.0 ? textFrame.height : ceil(font.lineHeight)
        return CGRect(x: textFrame.minX - advance(font: font, count: count), y: textFrame.minY + floorToScreenPixels((line - box) * 0.5), width: box, height: box)
    }

    private static func updateCount(_ count: String?, on layer: CALayer, font: UIFont, color: UIColor) {
        let old = layer.sublayers?.first(where: { $0.name == countName }) as? CATextLayer
        guard let count, !count.isEmpty else {
            old?.removeFromSuperlayer()
            return
        }
        let text: CATextLayer
        if let old {
            text = old
        } else {
            text = CATextLayer()
            text.name = countName
            text.contentsScale = UIScreenScale
            text.alignmentMode = .left
            layer.addSublayer(text)
        }
        let size = (count as NSString).size(withAttributes: [.font: font])
        let box = side(font: font)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        text.font = font
        text.fontSize = font.pointSize
        text.foregroundColor = color.cgColor
        text.string = count
        text.frame = CGRect(x: box + max(2.0, floorToScreenPixels(font.pointSize * 0.15)), y: floorToScreenPixels((box - size.height) * 0.5), width: ceil(size.width) + 1.0, height: ceil(size.height))
        CATransaction.commit()
    }

    private static func emojiLayer(current: CALayer?, context: AccountContext, cache: AnimationCache, renderer: MultiAnimationRenderer, color: UIColor, font: UIFont, emojiId: Int64) -> CALayer {
        let layer: InlineStickerItemLayer
        if let current = current as? InlineStickerItemLayer, (current.value(forKey: idKey) as? NSNumber)?.int64Value == emojiId {
            layer = current
            layer.dynamicColor = color
        } else {
            current?.removeFromSuperlayer()
            let point = floor(side(font: font) * 1.3)
            layer = InlineStickerItemLayer(context: context, userLocation: .other, attemptSynchronousLoad: false, emoji: ChatTextInputTextCustomEmojiAttribute(interactivelySelectedFromPackId: nil, fileId: emojiId, file: nil), file: nil, cache: cache, renderer: renderer, placeholderColor: color.withMultipliedAlpha(0.2), pointSize: CGSize(width: point, height: point), dynamicColor: color)
            layer.setValue(NSNumber(value: emojiId), forKey: idKey)
        }
        let loop = context.sharedContext.energyUsageSettings.loopEmoji
        if layer.isVisibleForAnimations != loop {
            layer.isVisibleForAnimations = loop
        }
        return layer
    }

    public static func place(current: CALayer?, parent: CALayer, mark: Mark?, context: AccountContext, cache: AnimationCache, renderer: MultiAnimationRenderer, textFrame: CGRect, font: UIFont, color: UIColor, move: ((CALayer, CGRect) -> Void)? = nil) -> CALayer? {
        guard let mark else {
            current?.removeFromSuperlayer()
            return nil
        }
        let target = frame(textFrame: textFrame, font: font, count: mark.count)
        let layer = emojiLayer(current: current, context: context, cache: cache, renderer: renderer, color: color, font: font, emojiId: mark.emojiId)
        updateCount(mark.count, on: layer, font: font, color: color)
        if layer.superlayer == nil {
            parent.addSublayer(layer)
            layer.frame = target
        } else if let move {
            move(layer, target)
        } else {
            layer.frame = target
        }
        return layer
    }

    public static func listPrefix(_ message: EngineRawMessage, font: UIFont, color: UIColor) -> NSAttributedString? {
        guard SnowSettings.shared.udlKorzina, message.udlDeletedAt != nil else { return nil }
        let text = NSMutableAttributedString(string: "\u{1F5D1} ", font: font, textColor: color)
        text.addAttribute(ChatTextInputAttributes.customEmoji, value: ChatTextInputTextCustomEmojiAttribute(interactivelySelectedFromPackId: nil, fileId: Udl.emojiId, file: nil), range: NSRange(location: 0, length: ("\u{1F5D1}" as NSString).length))
        return text
    }
}
