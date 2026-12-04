import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import UndoUI
import SnowSkr
import SnowZamok
import SnowListUI
import SnowStrings

func snowMuted() -> Signal<Set<Int64>, NoError> {
    let signal = Signal<Set<Int64>, NoError> { subscriber in
        subscriber.putNext(SkrMute.all())
        let token = SkrMute.observe { subscriber.putNext(SkrMute.all()) }
        return ActionDisposable { SkrMute.stopObserving(token) }
    }
    return signal |> distinctUntilChanged
}

func snowLockNeeds(_ peerId: EnginePeer.Id) -> Bool {
    Zamok.shared.needsUnlock(peerId.toInt64())
}

func snowLockGate(context: AccountContext, peerId: EnginePeer.Id, proceed: @escaping () -> Void) -> Bool {
    if !Zamok.shared.needsUnlock(peerId.toInt64()) { return false }
    zamokAuth(context: context, peerId: peerId) { ok in
        if ok { proceed() }
    }
    return true
}

extension ChatControllerImpl {
    func snowLockCheck() {
        guard isNodeLoaded, let peerId = chatLocation.peerId else { return }
        guard case .standard(.default) = presentationInterfaceState.mode else { return }
        NotificationCenter.default.removeObserver(self, name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(snowLockActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        if view.isHidden || !Zamok.shared.needsUnlock(peerId.toInt64()) { return }
        view.isHidden = true
        zamokAuth(context: context, peerId: peerId) { [weak self] ok in
            guard let self else { return }
            if ok { self.view.isHidden = false } else { self.dismiss() }
        }
    }

    @objc func snowLockActive() {
        if isNodeLoaded, view.window != nil { snowLockCheck() }
    }

    func snowZamokItem(peerId: EnginePeer.Id) -> (title: String, icon: String, action: () -> Void) {
        return (zamokMenuTitle(peerId: peerId), "Chat/Context Menu/Lock", { [weak self] in
            guard let self else { return }
            zamokToggle(context: self.context, peerId: peerId, controller: self, fromChat: true, onLocked: { [weak self] in
                guard let self else { return }
                if let nav = self.navigationController as? NavigationController {
                    var controllers = nav.viewControllers
                    if let index = controllers.firstIndex(where: { $0 === self }), index > 0 {
                        controllers.removeSubrange(index...)
                        nav.setViewControllers(controllers, animated: true)
                        return
                    }
                }
                self.dismiss()
            })
        })
    }

    func snowSkrItem(peerId: EnginePeer.Id) -> (title: String, icon: String, action: () -> Void) {
        let acc = context.account.peerId.toInt64()
        let peer = peerId.toInt64()
        let hidden = SkrChats.shared.has(acc: acc, peer: peer)
        return (hidden ? L("skr.returnList") : L("chat.hideChat"), hidden ? "Peer Info/ShowIcon" : "Peer Info/HideIcon", { [weak self] in
            guard let self else { return }
            if hidden {
                SkrChats.shared.show(acc: acc, peers: [peer])
                self.snowSkrToast(L("skr.chatBack"))
                return
            }
            SkrChats.shared.hide(acc: acc, peers: [peer])
            guard let nav = self.navigationController as? NavigationController, nav.topViewController === self else {
                self.snowSkrToast(L("skr.chatHidden"))
                return
            }
            let controllers = nav.viewControllers
            let below: ViewController? = controllers.count >= 2 ? controllers[controllers.count - 2] as? ViewController : nil
            let context = self.context
            self.dismiss()
            if let below { skrToast(context: context, controller: below) }
        })
    }

    private func snowSkrToast(_ text: String) {
        present(UndoOverlayController(
            presentationData: presentationData,
            content: .succeed(text: text, timeout: nil, customUndoText: nil),
            elevatedLayout: false,
            position: .bottom,
            animateInAsReplacement: false,
            action: { _ in true }
        ), in: .current)
    }
}
