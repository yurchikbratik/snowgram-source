import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ComponentFlow
import EmojiStatusComponent
import ChatNavigationButton
import ChatPresentationInterfaceState
import NavigationBarNode
import SnowPrz
import SnowSettings
import SnowStrings

private let przEmoji: Int64 = 5409368076447657845

final class PrzKnopkaNode: ASDisplayNode {
    private let context: AccountContext
    private let emoji = ComponentView<Empty>()
    private var on = false
    private var color: UIColor = .white

    init(context: AccountContext) {
        self.context = context
        super.init()
        isUserInteractionEnabled = false
    }

    override func calculateSizeThatFits(_ constrainedSize: CGSize) -> CGSize {
        CGSize(width: 44.0, height: 44.0)
    }

    func update(on: Bool, theme: PresentationTheme, animated: Bool) {
        self.on = on
        color = theme.chat.inputPanel.panelControlColor
        draw(animated: animated)
    }

    override func layout() {
        super.layout()
        draw(animated: false)
    }

    private func draw(animated: Bool) {
        let size = bounds.width > 0.0 ? bounds.size : CGSize(width: 44.0, height: 44.0)
        let es = CGSize(width: 26.0, height: 26.0)
        let _ = emoji.update(
            transition: .immediate,
            component: AnyComponent(EmojiStatusComponent(
                context: context,
                animationCache: context.animationCache,
                animationRenderer: context.animationRenderer,
                content: .animation(content: .customEmoji(fileId: przEmoji), size: es, placeholderColor: color.withMultipliedAlpha(0.15), themeColor: color, loopMode: .count(1)),
                isVisibleForAnimations: true,
                useSharedAnimation: true,
                action: nil
            )),
            environment: {},
            containerSize: es
        )
        guard let v = emoji.view else { return }
        if v.superview == nil {
            v.isUserInteractionEnabled = false
            view.addSubview(v)
        }
        v.bounds = CGRect(origin: CGPoint(), size: es)
        v.center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
        let apply = {
            v.alpha = self.on ? 1.0 : 0.35
            v.transform = self.on ? .identity : CGAffineTransform(scaleX: 0.86, y: 0.86)
        }
        if animated { UIView.animate(withDuration: 0.2, animations: apply) } else { apply() }
    }
}

extension ChatControllerImpl {
    func snowPrzKnopka(_ state: ChatPresentationInterfaceState) -> ChatNavigationButton? {
        guard case let .peer(peerId) = state.chatLocation, state.subject == nil else { return nil }
        let on = PrzChats.shared.has(peerId.toInt64(), acc: context.account.peerId.toInt64())
        if !SnowSettings.shared.przKnopka && !on { return nil }
        guard case .standard(.default) = state.mode, state.interfaceState.selectionState == nil, state.search == nil else { return nil }
        guard let peer = state.renderedPeer?.peer else { return nil }
        var ok = false
        if let user = peer as? TelegramUser {
            ok = user.id != context.account.peerId && user.botInfo == nil
        } else if peer is TelegramGroup {
            ok = true
        } else if let channel = peer as? TelegramChannel, case .group = channel.info, !channel.isMonoForum {
            ok = true
        }
        if !ok { return nil }
        if let b = snowPrzButton, let node = b.buttonItem.customDisplayNode as? PrzKnopkaNode {
            node.update(on: on, theme: presentationData.theme, animated: false)
            return b
        }
        let node = PrzKnopkaNode(context: context)
        node.update(on: on, theme: presentationData.theme, animated: false)
        guard let item = UIBarButtonItem(customDisplayNode: node) else { return nil }
        item.target = self
        item.action = #selector(self.snowPrzPressed)
        item.requiresOwnSection = true
        item.accessibilityLabel = L("prz.ghostChat")
        let b = ChatNavigationButton(action: .spacer, buttonItem: item)
        snowPrzButton = b
        return b
    }

    @objc func snowPrzPressed() {
        guard case let .peer(peerId) = chatLocation else { return }
        let on = PrzChats.shared.toggle(peerId.toInt64(), acc: context.account.peerId.toInt64())
        if !on { snowPrzRelease() }
        (snowPrzButton?.buttonItem.customDisplayNode as? PrzKnopkaNode)?.update(on: on, theme: presentationData.theme, animated: true)
        snowToast(on ? L("prz.ghostChat2") : L("prz.ghostOff"))
    }
}

func snowPrzFadeIn(bar: NavigationBar?, items: [UIBarButtonItem]) {
    let bar = bar as? NavigationBarNode
    let views: [UIView] = items.compactMap { item in
        bar?.rightButtonCapsule(for: item)?.container ?? item.customDisplayNode?.view
    }
    if views.isEmpty { return }
    for v in views {
        v.layer.removeAnimation(forKey: "opacity")
        v.alpha = 0.0
    }
    var done = false
    let show = {
        if done { return }
        done = true
        UIView.animate(withDuration: 0.3, delay: 0.0, options: [.curveEaseOut, .allowUserInteraction], animations: {
            views.forEach { $0.alpha = 1.0 }
        })
    }
    bar?.snowGlassReleased = show
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.7, execute: show)
}

private struct SlabyyAkk {
    weak var context: AccountContext?
}

private var przAkk: [Int64: SlabyyAkk] = [:]
private var przAkkDisposable: Disposable?
private let przQueue = DispatchQueue(label: "snow.prz.release", qos: .utility)

func snowPrzAttach(context: AccountContext) {
    if przAkkDisposable != nil { return }
    SnowSettings.shared.observe { k in
        if k.isEmpty || k == "przMode" || k == "przReads" { snowPrzRelease() }
    }
    przAkkDisposable = (context.sharedContext.activeAccountContexts
    |> deliverOnMainQueue).startStrict(next: { value in
        var next: [Int64: SlabyyAkk] = [:]
        for (_, c, _) in value.accounts {
            snowOdnPreload(context: c)
            let acc = c.account.peerId.toInt64()
            if przAkk[acc]?.context == nil {
                let engine = c.engine
                przQueue.async { engine.messages.snowReleaseHeldReads() }
            }
            next[acc] = SlabyyAkk(context: c)
        }
        przAkk = next
    })
}

func snowPrzRelease() {
    let engines = przAkk.values.compactMap { $0.context?.engine }
    if engines.isEmpty { return }
    przQueue.async {
        engines.forEach { $0.messages.snowReleaseHeldReads() }
    }
}
