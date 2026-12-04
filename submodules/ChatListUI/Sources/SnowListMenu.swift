import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import ComponentFlow
import HorizontalTabsComponent
import ChatListTitleView
import NavigationBarComponent
import SnowSkr
import SnowZamok
import SnowList
import SnowListUI
import SnowSettings
import SnowStrings

private var titleEntryDone = false

func snowTitleEntry() {
    if titleEntryDone { return }
    titleEntryDone = true
    skrAuthenticate = { context, completion in
        zamokAuth(context: context, peerId: nil, completion: completion)
    }
    snowChatListTitleEntry = { context in
        guard let nav = context.sharedContext.mainWindow?.viewController as? NavigationController else { return }
        skrOpen(context: context, push: { [weak nav] screen in nav?.pushViewController(screen) })
    }
}

func snowArchiveTabs(context: AccountContext, controller: ChatListControllerImpl?, theme: PresentationTheme, strings: PresentationStrings) -> AnyComponent<Empty>? {
    guard let controller, controller.location == .chatList(groupId: .archive), !controller.previewing else { return nil }
    let acc = context.account.peerId.toInt64()
    let folders = SkrArhiv.shared.folders(acc: acc)
    if folders.isEmpty { return nil }
    var tabs: [HorizontalTabsComponent.Tab] = [
        HorizontalTabsComponent.Tab(
            id: AnyHashable(Int64(0)),
            content: .title(HorizontalTabsComponent.Tab.Title(text: strings.ChatList_Tabs_All, entities: [], enableAnimations: false)),
            badge: nil,
            action: { SkrArhiv.shared.setActive(acc: acc, id: 0) }
        )
    ]
    for folder in folders {
        let id = folder.id
        tabs.append(HorizontalTabsComponent.Tab(
            id: AnyHashable(id),
            content: .title(HorizontalTabsComponent.Tab.Title(text: folder.name, entities: [], enableAnimations: false)),
            badge: nil,
            action: { SkrArhiv.shared.setActive(acc: acc, id: id) },
            contextAction: { [weak controller] _, _ in
                skrFolderMenu(context: context, controller: controller, id: id)
            },
            contextAccessibilityLabel: strings.Common_More
        ))
    }
    return AnyComponent(HorizontalTabsComponent(
        context: context,
        theme: theme,
        tabs: tabs,
        selectedTab: AnyHashable(SkrArhiv.shared.activeId(acc: acc)),
        isEditing: false
    ))
}

func snowArchiveItems(context: AccountContext, controller: ChatListControllerImpl) -> [ContextMenuItem] {
    return [
        .separator,
        .action(ContextMenuActionItem(text: L("chat.newFolder"), icon: { theme in
            generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Add"), color: theme.contextMenu.primaryColor)
        }, action: { [weak controller] _, f in
            f(.default)
            skrNewFolder(context: context, controller: controller)
        })),
        .action(ContextMenuActionItem(text: L("chat.archiveFolders"), icon: { theme in
            generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Folder"), color: theme.contextMenu.primaryColor)
        }, action: { [weak controller] _, f in
            f(.default)
            controller?.push(skrFoldersScreen(context: context))
        }))
    ]
}

func snowReadAllItems(context: AccountContext) -> [ContextMenuItem] {
    if !SnowSettings.shared.menuReadAll { return [] }
    return [
        .separator,
        .action(ContextMenuActionItem(text: L("chat.markAll"), icon: { theme in
            generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/MarkAsRead"), color: theme.contextMenu.primaryColor)
        }, action: { _, f in
            f(.dismissWithoutContent)
            let _ = context.engine.messages.markAllChatsAsReadInteractively(items: [(groupId: .root, filterPredicate: nil), (groupId: .archive, filterPredicate: nil)]).startStandalone()
        }))
    ]
}

func snowTabsButton(parentController: ViewController?) -> NavigationBarComponent.Button? {
    guard ListTabs.barHidden, let tabBar = parentController?.parent as? TabBarController, !tabBar.controllers.isEmpty else { return nil }
    return NavigationBarComponent.Button(
        id: "snow_tabs_settings",
        content: .icon(imageName: "Chat/Context Menu/Settings"),
        action: { [weak tabBar] _ in
            guard let tabBar, !tabBar.controllers.isEmpty else { return }
            tabBar.selectedIndex = tabBar.controllers.count - 1
        },
        accessibilityLabel: L("obsh.settings")
    )
}

func snowArchiveMenuItems(context: AccountContext, controller: ChatListControllerImpl?) -> [ContextMenuItem] {
    return [
        .action(ContextMenuActionItem(text: L("chat.hiddenChats"), icon: { theme in
            generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Eye"), color: theme.contextMenu.primaryColor)
        }, action: { [weak controller] _, f in
            f(.default)
            skrOpen(context: context, push: { controller?.push($0) })
        })),
        .action(ContextMenuActionItem(text: L("chat.archiveFolders"), icon: { theme in
            generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Folder"), color: theme.contextMenu.primaryColor)
        }, action: { [weak controller] _, f in
            f(.default)
            controller?.push(skrFoldersScreen(context: context))
        }))
    ]
}

func snowChatItems(context: AccountContext, peerId: EnginePeer.Id, group: EngineChatList.Group, canHide: Bool, canLock: Bool, controller: ChatListControllerImpl?) -> [ContextMenuItem] {
    var items: [ContextMenuItem] = []
    func item(_ text: String, _ icon: String, _ run: @escaping () -> Void) -> ContextMenuItem {
        .action(ContextMenuActionItem(text: text, icon: { theme in
            generateTintedImage(image: UIImage(bundleImageName: icon), color: theme.contextMenu.primaryColor)
        }, action: { _, f in
            f(.default)
            run()
        }))
    }
    if canHide {
        items.append(item(L("chat.hideChat"), "Peer Info/HideIcon") {
            skrHide(context: context, peerId: peerId, controller: controller)
        })
        if group == .archive {
            items.append(item(L("chat.archiveFolder"), "Chat/Context Menu/Folder") {
                skrPickFolder(context: context, peerId: peerId, controller: controller)
            })
            if skrInFolder(context: context, peerId: peerId) {
                items.append(item(L("chat.removeArchive"), "Chat/Context Menu/Delete") {
                    skrUnfolder(context: context, peerId: peerId)
                })
            }
        }
    }
    if canLock && SnowSettings.shared.cmLock {
        items.append(item(zamokMenuTitle(peerId: peerId), "Chat/Context Menu/Lock") {
            zamokToggle(context: context, peerId: peerId, controller: controller, fromChat: false)
        })
    }
    return items
}
