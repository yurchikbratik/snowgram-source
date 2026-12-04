import Foundation
import UIKit
import Display
import AsyncDisplayKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ChatPresentationInterfaceState
import LegacyChatHeaderPanelComponent
import SnowStrings
import SnowMenu

public final class MenuNotePanel: ChatTitleAccessoryPanelNode {
    private let separator = ASDisplayNode()
    private let line = ASDisplayNode()
    private let button = HighlightableButtonNode()
    private let titleNode = ImmediateTextNode()
    private let textNode = ImmediateTextNode()
    private let close = HighlightableButtonNode()
    private let area = AccessibilityAreaNode()

    private var theme: PresentationTheme?
    private var peer: EnginePeer.Id?
    private var acc: EnginePeer.Id?
    private let edit: (EnginePeer.Id) -> Void
    private let changed: () -> Void

    public init(edit: @escaping (EnginePeer.Id) -> Void, changed: @escaping () -> Void) {
        self.edit = edit
        self.changed = changed
        super.init()

        separator.isLayerBacked = true
        line.isLayerBacked = true
        line.cornerRadius = 1.0
        titleNode.maximumNumberOfLines = 1
        titleNode.isUserInteractionEnabled = false
        textNode.maximumNumberOfLines = 1
        textNode.isUserInteractionEnabled = false
        close.hitTestSlop = UIEdgeInsets(top: -8.0, left: -8.0, bottom: -8.0, right: -8.0)
        close.displaysAsynchronously = false
        area.accessibilityTraits = .button

        addSubnode(separator)
        button.addTarget(self, action: #selector(pressed), forControlEvents: .touchUpInside)
        addSubnode(button)
        addSubnode(line)
        addSubnode(titleNode)
        addSubnode(textNode)
        close.addTarget(self, action: #selector(closePressed), forControlEvents: .touchUpInside)
        addSubnode(close)
        addSubnode(area)
    }

    public static func shows(acc: EnginePeer.Id, peer: EnginePeer.Id) -> Bool {
        !MenuNotes.banner(acc: acc.toInt64(), peer: peer.toInt64()).isEmpty
    }

    override public func updateLayout(width: CGFloat, leftInset: CGFloat, rightInset: CGFloat, transition: ContainedViewLayoutTransition, interfaceState: ChatPresentationInterfaceState) -> LayoutResult {
        let theme = interfaceState.theme
        if theme !== self.theme {
            self.theme = theme
            close.setImage(generateImage(CGSize(width: 12.0, height: 12.0), contextGenerator: { size, ctx in
                ctx.clear(CGRect(origin: CGPoint(), size: size))
                ctx.setStrokeColor(theme.chat.inputPanel.panelControlColor.cgColor)
                ctx.setLineWidth(1.33)
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: 1.0, y: 1.0))
                ctx.addLine(to: CGPoint(x: size.width - 1.0, y: size.height - 1.0))
                ctx.strokePath()
                ctx.move(to: CGPoint(x: size.width - 1.0, y: 1.0))
                ctx.addLine(to: CGPoint(x: 1.0, y: size.height - 1.0))
                ctx.strokePath()
            }), for: [])
            separator.backgroundColor = theme.rootController.navigationBar.separatorColor
            line.backgroundColor = theme.chat.inputPanel.panelControlAccentColor
        }

        peer = interfaceState.chatLocation.peerId
        acc = interfaceState.accountPeerId
        let note = peer.map { MenuNotes.banner(acc: interfaceState.accountPeerId.toInt64(), peer: $0.toInt64()) } ?? ""
        let text = note.replacingOccurrences(of: "\n", with: " ")

        let height: CGFloat = 50.0
        let contentLeft = leftInset + 10.0
        let closeSize = close.measure(CGSize(width: 100.0, height: 100.0))
        let closeFrame = CGRect(origin: CGPoint(x: width - 14.0 - rightInset - closeSize.width, y: floorToScreenPixels((height - closeSize.height) / 2.0)), size: closeSize)
        transition.updateFrame(node: close, frame: closeFrame)
        transition.updateFrame(node: line, frame: CGRect(x: contentLeft, y: 8.0, width: 2.0, height: height - 16.0))

        let textLeft = contentLeft + 10.0
        let textWidth = max(1.0, closeFrame.minX - 10.0 - textLeft)
        let title = L("settings.chatNote")
        titleNode.attributedText = NSAttributedString(string: title, font: Font.medium(14.0), textColor: theme.chat.inputPanel.panelControlAccentColor)
        textNode.attributedText = NSAttributedString(string: text, font: Font.regular(14.0), textColor: theme.chat.inputPanel.primaryTextColor)
        let titleSize = titleNode.updateLayout(CGSize(width: textWidth, height: 100.0))
        let textSize = textNode.updateLayout(CGSize(width: textWidth, height: 100.0))
        transition.updateFrame(node: titleNode, frame: CGRect(origin: CGPoint(x: textLeft, y: 7.0), size: titleSize))
        transition.updateFrame(node: textNode, frame: CGRect(origin: CGPoint(x: textLeft, y: 26.0), size: textSize))

        transition.updateFrame(node: button, frame: CGRect(x: 0.0, y: 0.0, width: width, height: height))
        transition.updateFrame(node: separator, frame: CGRect(x: 0.0, y: 0.0, width: width, height: UIScreenPixel))
        area.frame = CGRect(x: 0.0, y: 0.0, width: width, height: height)
        area.accessibilityLabel = title + ", " + text

        return LayoutResult(backgroundHeight: height, insetHeight: height, hitTestSlop: 0.0)
    }

    @objc private func pressed() {
        if let peer { edit(peer) }
    }

    @objc private func closePressed() {
        guard let peer, let acc else { return }
        MenuNotes.hideBanner(acc: acc.toInt64(), peer: peer.toInt64())
        changed()
    }

    override public func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if let result = close.hitTest(CGPoint(x: point.x - close.frame.minX, y: point.y - close.frame.minY), with: event) {
            return result
        }
        return super.hitTest(point, with: event)
    }
}
