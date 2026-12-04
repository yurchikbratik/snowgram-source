import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramCore
import SnowSettings

public final class UdlFade {
    private var was = false
    private var lastStableId: UInt32?

    public init() {
    }

    public func update(message: EngineRawMessage, isPreview: Bool, node: ASDisplayNode) {
        let s = SnowSettings.shared
        let deleted = message.udlDeletedAt != nil
        let same = lastStableId == message.stableId
        lastStableId = message.stableId
        var alpha: CGFloat = 1.0
        if deleted {
            alpha = CGFloat(100 - max(0, min(90, s.udlProzrach))) / 100.0
        }
        let group = alpha < 0.999
        if node.allowsGroupOpacity != group && (deleted || was) {
            node.allowsGroupOpacity = group
        }
        if deleted && !was && same && s.udlEffekt && !isPreview && node.alpha > 0.99 {
            node.alpha = alpha
            node.layer.removeAnimation(forKey: "opacity")
            node.layer.animateAlpha(from: 1.0, to: alpha, duration: 0.6)
        } else if abs(node.alpha - alpha) > 0.001 && (deleted || was) {
            node.alpha = alpha
        }
        was = deleted
    }
}
