import Foundation
import UIKit
import LocalAuthentication
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import PasscodeUI
import UndoUI
import SnowSkr
import SnowZamok
import SnowSettings
import SnowStrings

private enum Method {
    case biometrics, deviceOwner, code, nothing
}

private final class Once {
    private(set) var done = false
    private let action: (Bool) -> Void

    init(_ action: @escaping (Bool) -> Void) {
        self.action = action
    }

    func call(_ value: Bool) {
        if done { return }
        done = true
        action(value)
    }
}

private var promptActive = false
private var lifecycle: [NSObjectProtocol] = []

private func canEvaluate(_ policy: LAPolicy) -> Bool {
    LAContext().canEvaluatePolicy(policy, error: nil)
}

private func method() -> Method {
    let hasCode = Zamok.shared.hasCode
    if SnowSettings.shared.zamokFaceId && canEvaluate(.deviceOwnerAuthenticationWithBiometrics) {
        return hasCode ? .biometrics : .deviceOwner
    }
    if hasCode { return .code }
    return canEvaluate(.deviceOwnerAuthentication) ? .deviceOwner : .nothing
}

public func zamokAvailable() -> Bool {
    if case .nothing = method() { return false }
    return true
}

public func zamokAuth(context: AccountContext, peerId: EnginePeer.Id?, completion: @escaping (Bool) -> Void) {
    if promptActive {
        completion(false)
        return
    }
    let once = Once { ok in
        promptActive = false
        if ok, let peerId { Zamok.shared.markUnlocked(peerId.toInt64()) }
        completion(ok)
    }
    promptActive = true
    switch method() {
    case .nothing:
        once.call(true)
    case .code:
        askCode(context, nil, once)
    case .biometrics:
        evaluate(context, .deviceOwnerAuthenticationWithBiometrics, codeFallback: true, once)
    case .deviceOwner:
        evaluate(context, .deviceOwnerAuthentication, codeFallback: false, once)
    }
}

private func evaluate(_ context: AccountContext, _ policy: LAPolicy, codeFallback: Bool, _ once: Once) {
    let la = LAContext()
    if codeFallback { la.localizedFallbackTitle = L("skr.enterCode") }
    let cover = context.sharedContext.appLockContext.beginBiometricAuthentication()
    la.evaluatePolicy(policy, localizedReason: L("skr.openLocked"), reply: { ok, error in
        DispatchQueue.main.async {
            cover.dispose()
            la.invalidate()
            if ok {
                once.call(true)
                return
            }
            var useCode = false
            if codeFallback, let error = error as? LAError {
                switch error.code {
                case .userFallback, .authenticationFailed, .biometryLockout, .biometryNotAvailable, .biometryNotEnrolled: useCode = true
                default: break
                }
            }
            if useCode { askCode(context, nil, once) } else { once.call(false) }
        }
    })
}

private func presentNative(_ context: AccountContext, _ alert: UIAlertController, _ once: Once) {
    guard let window = context.sharedContext.mainWindow else {
        once.call(false)
        return
    }
    window.presentNative(alert)
    DispatchQueue.main.async {
        if alert.presentingViewController == nil, !once.done { once.call(false) }
    }
}

private func askCode(_ context: AccountContext, _ message: String?, _ once: Once) {
    let zamok = Zamok.shared
    let wait = zamok.secondsToWait()
    if wait > 0 {
        let left: String
        if wait >= 3600 {
            left = "\((wait + 3599) / 3600) " + L("zvonok.h")
        } else if wait >= 60 {
            left = "\((wait + 59) / 60) " + L("sess.min")
        } else {
            left = "\(wait) " + L("skr.s")
        }
        let alert = UIAlertController(title: nil, message: L("skr.tryAgain") + " " + left, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("zvonok.close"), style: .cancel, handler: { _ in once.call(false) }))
        presentNative(context, alert, once)
        return
    }
    let numeric = zamok.codeIsNumeric
    let alert = UIAlertController(title: L("settings.codeLocked"), message: message, preferredStyle: .alert)
    alert.addTextField { field in
        field.isSecureTextEntry = true
        field.keyboardType = numeric ? .numberPad : .default
        field.textAlignment = .center
        field.placeholder = L("skr.code")
    }
    alert.addAction(UIAlertAction(title: L("sess.cancel"), style: .cancel, handler: { _ in once.call(false) }))
    alert.addAction(UIAlertAction(title: L("skr.open"), style: .default, handler: { [weak alert] _ in
        switch zamok.check(alert?.textFields?.first?.text ?? "") {
        case .right:
            once.call(true)
        case .wrong:
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { askCode(context, L("skr.wrongCode"), once) }
        case .wait:
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { askCode(context, nil, once) }
        }
    }))
    presentNative(context, alert, once)
}

public func zamokSetup(context: AccountContext, controller: ViewController?, change: Bool, completion: @escaping () -> Void) {
    let setup = PasscodeSetupController(context: context, mode: .setup(change: change, .digits4))
    setup.title = L("settings.codeLocked")
    setup.complete = { [weak setup] code, numeric in
        Zamok.shared.setCode(code, numeric: numeric)
        setup?.dismiss()
        completion()
    }
    controller?.push(setup)
}

private func toast(_ context: AccountContext, _ controller: ViewController?, _ text: String) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    controller?.present(UndoOverlayController(
        presentationData: presentationData,
        content: .succeed(text: text, timeout: nil, customUndoText: nil),
        elevatedLayout: false,
        position: .bottom,
        animateInAsReplacement: false,
        action: { _ in true }
    ), in: .window(.root))
}

public func zamokMenuTitle(peerId: EnginePeer.Id) -> String {
    Zamok.shared.isLocked(peerId.toInt64()) ? L("skr.removeLock") : L("skr.lockChat")
}

public func zamokToggle(context: AccountContext, peerId: EnginePeer.Id, controller: ViewController?, fromChat: Bool, onLocked: (() -> Void)? = nil) {
    let zamok = Zamok.shared
    let peer = peerId.toInt64()
    if zamok.isLocked(peer) {
        let remove = {
            zamok.setLocked(peer, false)
            toast(context, controller, L("skr.lockRemoved"))
        }
        if !fromChat && zamok.needsUnlock(peer) {
            zamokAuth(context: context, peerId: nil) { ok in
                if ok { remove() }
            }
        } else {
            remove()
        }
        return
    }
    let apply = {
        zamok.setLocked(peer, true)
        toast(context, controller, L("chat.chatLocked"))
        onLocked?()
    }
    if zamokAvailable() {
        apply()
        return
    }
    dlgYesNo(context, controller, title: nil, text: L("skr.setCode"), ok: L("skr.setCode2")) {
        zamokSetup(context: context, controller: controller, change: false, completion: apply)
    }
}

public func zamokRelockTitle(_ seconds: Int) -> String {
    switch seconds {
    case 0: return L("sess.immediately")
    case 60: return L("zvonok.after1")
    case 300: return L("zvonok.after5")
    case 900: return L("zvonok.after15")
    default: return L("zvonok.afterRestart")
    }
}

public func zamokCodeValue() -> String {
    Zamok.shared.hasCode ? L("zvonok.set") : L("zvonok.notSet")
}

public func zamokListValue() -> String {
    let count = Zamok.shared.lockedIds().count
    return count == 0 ? "" : String(count)
}

private func guarded(_ context: AccountContext, _ apply: @escaping () -> Void) {
    if !Zamok.shared.hasAny && !SkrChats.shared.anyAcc {
        apply()
        return
    }
    zamokAuth(context: context, peerId: nil) { ok in
        if ok { apply() }
    }
}

public func zamokCodeTap(context: AccountContext, controller: ViewController?, refresh: @escaping () -> Void) {
    if !Zamok.shared.hasCode {
        guarded(context) {
            zamokSetup(context: context, controller: controller, change: false, completion: refresh)
        }
        return
    }
    guarded(context) {
        dlgChoice(context, controller, title: L("settings.codeLocked"), options: [
            (title: L("zvonok.changeCode"), value: 0),
            (title: L("zvonok.removeCode"), value: 1)
        ]) { value in
            if value == 0 {
                zamokSetup(context: context, controller: controller, change: true, completion: refresh)
            } else {
                dlgYesNo(context, controller, title: nil, text: L("zvonok.removeCodeLocked"), ok: L("zvonok.removeCode"), destructive: true) {
                    Zamok.shared.clearCode()
                    refresh()
                }
            }
        }
    }
}

public func zamokRelockTap(context: AccountContext, controller: ViewController?, refresh: @escaping () -> Void) {
    let options = Zamok.relockOptions.map { (title: zamokRelockTitle($0), value: $0) }
    dlgChoice(context, controller, title: L("settings.lockAgain"), options: options, current: SnowSettings.shared.zamokRelock) { value in
        SnowSettings.shared.zamokRelock = value
        refresh()
    }
}

public func zamokListTap(context: AccountContext, controller: ViewController?) {
    guarded(context) {
        controller?.push(zamokScreen(context: context))
    }
}

private func zamokScreen(context: AccountContext) -> ViewController {
    let ids = Signal<[Int64], NoError> { subscriber in
        subscriber.putNext(Zamok.shared.lockedIds())
        let token = Zamok.shared.observe { subscriber.putNext(Zamok.shared.lockedIds()) }
        return ActionDisposable { Zamok.shared.stopObserving(token) }
    }
    |> distinctUntilChanged
    return peerList(
        context: context,
        title: .single(L("settings.lockedChats")),
        empty: L("skr.noLocked"),
        removeTitle: L("skr.unlock"),
        ids: ids,
        open: { peer, controller in
            guard let nav = controller?.navigationController as? NavigationController else { return }
            Zamok.shared.markUnlocked(peer.id.toInt64())
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: nav, context: context, chatLocation: .peer(peer)))
        },
        remove: { Zamok.shared.setLocked($0[0], false) }
    )
}

public func zamokWatchApp() {
    if !lifecycle.isEmpty { return }
    let center = NotificationCenter.default
    lifecycle.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
        Zamok.shared.didEnterBackground()
    })
    lifecycle.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
        Zamok.shared.willEnterForeground()
    })
}
