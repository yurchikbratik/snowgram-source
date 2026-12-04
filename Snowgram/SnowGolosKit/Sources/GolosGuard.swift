/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import PresentationDataUtils
import SnowSettings
import SnowStrings

public enum GolosGuard {
    public static func previewFirst(isUnknownUser: Bool) -> Bool {
        let s = SnowSettings.shared
        return s.voiceConfirm || (s.voiceWarnUnknown && isUnknownUser)
    }

    public static func warnIfUnknown(context: AccountContext, peerId: EnginePeer.Id, present: @escaping (ViewController) -> Void, proceed: @escaping () -> Void) {
        if !SnowSettings.shared.voiceWarnUnknown || peerId.namespace != Namespaces.Peer.CloudUser || peerId == context.account.peerId {
            proceed()
            return
        }
        let _ = (context.engine.data.get(
            TelegramEngine.EngineData.Item.Peer.Peer(id: peerId),
            TelegramEngine.EngineData.Item.Peer.IsContact(id: peerId)
        )
        |> deliverOnMainQueue).startStandalone(next: { peer, isContact in
            guard let peer = peer, case let .user(user) = peer, user.botInfo == nil, !isContact else {
                proceed()
                return
            }
            let data = context.sharedContext.currentPresentationData.with { $0 }
            present(textAlertController(
                context: context,
                title: L("zvonok.sendVoice"),
                text: L("zvonok.notContacts", peer.compactDisplayTitle),
                actions: [
                    TextAlertAction(type: .genericAction, title: data.strings.Common_Cancel, action: {}),
                    TextAlertAction(type: .defaultAction, title: L("zvonok.send"), action: {
                        proceed()
                    })
                ]
            ))
        })
    }
}
