/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import UIKit
import UniformTypeIdentifiers
import UserNotifications
import Display
import TelegramPresentationData
import AccountContext
import PresentationDataUtils
import SnowStrings

public final class ToolsHost {
    public let shared: SharedAccountContext
    public let present: (ViewController) -> Void
    public let refresh: () -> Void

    public init(shared: SharedAccountContext, present: @escaping (ViewController) -> Void, refresh: @escaping () -> Void = {}) {
        self.shared = shared
        self.present = present
        self.refresh = refresh
    }

    public func message(_ text: String) {
        let strings = shared.currentPresentationData.with { $0 }.strings
        present(textAlertController(sharedContext: shared, title: nil, text: text, actions: [TextAlertAction(type: .defaultAction, title: strings.Common_OK, action: {})]))
    }

    public func confirm(title: String?, text: String, button: String, destructive: Bool = false, apply: @escaping () -> Void) {
        present(textAlertController(sharedContext: shared, title: title, text: text, actions: [
            TextAlertAction(type: .genericAction, title: L("sess.cancel"), action: {}),
            TextAlertAction(type: destructive ? .destructiveAction : .defaultAction, title: button, action: apply)
        ]))
    }

    public func askRestart(_ text: String) {
        present(textAlertController(sharedContext: shared, title: L("obsh.restartNeeded"), text: text, actions: [
            TextAlertAction(type: .defaultAction, title: L("vhod.restartNow"), action: { toolsRestart() })
        ], dismissOnOutsideTap: false))
    }

    public func choice(_ title: String?, _ options: [String], apply: @escaping (Int) -> Void) {
        let sheet = ActionSheetController(presentationData: shared.currentPresentationData.with { $0 })
        var items: [ActionSheetItem] = []
        if let title { items.append(ActionSheetTextItem(title: title)) }
        for (i, o) in options.enumerated() {
            items.append(ActionSheetButtonItem(title: o, color: .accent, action: { [weak sheet] in
                sheet?.dismissAnimated()
                apply(i)
            }))
        }
        sheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            ActionSheetItemGroup(items: [ActionSheetButtonItem(title: L("sess.cancel"), color: .accent, font: .bold, action: { [weak sheet] in sheet?.dismissAnimated() })])
        ])
        present(sheet)
    }

    public func offerRestart() {
        confirm(title: L("vhod.restartNeeded"), text: L("vhod.changeApplies"), button: L("vhod.restartNow")) { toolsRestart() }
    }

    public func pick(folder: Bool, done: @escaping (URL?) -> Void) {
        let picker = folder ? UIDocumentPickerViewController(forOpeningContentTypes: [UTType.folder]) : UIDocumentPickerViewController(forOpeningContentTypes: [UTType.item], asCopy: true)
        picker.allowsMultipleSelection = false
        let delegate = PickDelegate { url in
            PickDelegate.active = nil
            done(url)
        }
        PickDelegate.active = delegate
        picker.delegate = delegate
        shared.applicationBindings.presentNativeController(picker)
    }

    public func share(_ url: URL, done: @escaping () -> Void) {
        let c = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        c.completionWithItemsHandler = { _, _, _, _ in done() }
        if let popover = c.popoverPresentationController {
            if let window = shared.applicationBindings.getTopWindow() {
                popover.sourceView = window
                popover.sourceRect = CGRect(x: window.bounds.midX, y: window.bounds.midY, width: 0.0, height: 0.0)
            }
            popover.permittedArrowDirections = []
        }
        shared.applicationBindings.presentNativeController(c)
    }
}

public func toolsRestart() {
    let content = UNMutableNotificationContent()
    content.title = "Snowgram"
    content.body = L("vhod.tapOpen")
    let request = UNNotificationRequest(identifier: "snowgram.restart", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1.0, repeats: false))
    UNUserNotificationCenter.current().add(request) { _ in
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { exit(0) }
    }
}

public func toolsStamp() -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyyMMdd-HHmm"
    return f.string(from: Date())
}

private final class PickDelegate: NSObject, UIDocumentPickerDelegate {
    static var active: PickDelegate?
    private var done: ((URL?) -> Void)?

    init(_ done: @escaping (URL?) -> Void) {
        self.done = done
    }

    private func finish(_ url: URL?) {
        let d = done
        done = nil
        d?(url)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        finish(urls.first)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        finish(nil)
    }
}
