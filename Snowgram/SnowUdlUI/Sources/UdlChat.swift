import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import WallpaperBackgroundNode

public final class UdlChat: ViewController {
    private let context: AccountContext
    private var presentationData: PresentationData
    private var themeDisposable: Disposable?
    private let messages: Signal<[EngineMessage], NoError>
    private let action: ((UdlChat) -> Void)?
    private var disposable: Disposable?

    private var screen: UdlChatNode {
        self.displayNode as! UdlChatNode
    }

    public init(context: AccountContext, title: String, messages: Signal<[EngineMessage], NoError>, actionTitle: String?, action: ((UdlChat) -> Void)?) {
        self.context = context
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.messages = messages
        self.action = action

        super.init(navigationBarPresentationData: NavigationBarPresentationData(presentationData: self.presentationData))

        self.statusBar.statusBarStyle = self.presentationData.theme.rootController.statusBarStyle.style
        self.title = title
        self.navigationItem.backBarButtonItem = UIBarButtonItem(title: self.presentationData.strings.Common_Back, style: .plain, target: nil, action: nil)
        if let actionTitle, action != nil {
            self.navigationItem.rightBarButtonItem = UIBarButtonItem(title: actionTitle, style: .plain, target: self, action: #selector(self.actionPressed))
        }

        self.themeDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).startStrict(next: { [weak self] pd in
            guard let self else { return }
            let old = self.presentationData
            self.presentationData = pd
            if old.theme !== pd.theme || old.chatWallpaper != pd.chatWallpaper {
                self.statusBar.statusBarStyle = pd.theme.rootController.statusBarStyle.style
                self.navigationBar?.updatePresentationData(NavigationBarPresentationData(presentationData: pd), transition: .immediate)
                if self.isNodeLoaded { self.screen.updatePresentationData(pd) }
            }
        })
    }

    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.disposable?.dispose()
        self.themeDisposable?.dispose()
    }

    @objc private func actionPressed() {
        self.action?(self)
    }

    override public func loadDisplayNode() {
        self.displayNode = UdlChatNode(context: self.context, presentationData: self.presentationData)
        self.displayNodeDidLoad()

        self.disposable = (self.messages
        |> take(1)
        |> deliverOnMainQueue).startStrict(next: { [weak self] messages in
            self?.screen.setMessages(messages)
        })
    }

    override public func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        self.screen.layout(layout, navigationHeight: self.navigationLayout(layout: layout).navigationFrame.maxY, transition: transition)
    }
}

private final class UdlChatNode: ASDisplayNode {
    private let context: AccountContext
    private var presentationData: PresentationData
    private var shown: [EngineMessage] = []
    private let background: WallpaperBackgroundNode
    private let list: ListViewImpl

    private var hasLayout = false
    private var pending: [EngineMessage]?
    private var inserted = false

    init(context: AccountContext, presentationData: PresentationData) {
        self.context = context
        self.presentationData = presentationData
        self.background = createWallpaperBackgroundNode(context: context, forChatDisplay: true)
        self.list = ListViewImpl()

        super.init()

        self.backgroundColor = presentationData.theme.list.plainBackgroundColor

        self.background.update(wallpaper: presentationData.chatWallpaper, animated: false)
        self.background.updateBubbleTheme(bubbleTheme: presentationData.theme, bubbleCorners: presentationData.chatBubbleCorners)

        self.list.rotated = true
        self.list.transform = CATransform3DMakeRotation(CGFloat.pi, 0.0, 0.0, 1.0)

        self.addSubnode(self.background)
        self.addSubnode(self.list)
    }

    func setMessages(_ messages: [EngineMessage]) {
        self.pending = messages
        self.insertPending()
    }

    private func insertPending() {
        guard hasLayout, !inserted, let messages = pending else { return }
        inserted = true
        pending = nil

        self.shown = messages
        var items: [ListViewInsertItem] = []
        for (index, message) in messages.reversed().enumerated() {
            let item = self.makeItem(message: message)
            items.append(ListViewInsertItem(index: index, previousIndex: nil, item: item, directionHint: nil))
        }
        if items.isEmpty { return }
        self.list.transaction(deleteIndices: [], insertIndicesAndItems: items, updateIndicesAndItems: [], options: [.Synchronous, .LowLatency], scrollToItem: nil, updateSizeAndInsets: nil, stationaryItemRange: nil, updateOpaqueState: nil, completion: { _ in })
    }

    func updatePresentationData(_ pd: PresentationData) {
        self.presentationData = pd
        self.backgroundColor = pd.theme.list.plainBackgroundColor
        self.background.update(wallpaper: pd.chatWallpaper, animated: false)
        self.background.updateBubbleTheme(bubbleTheme: pd.theme, bubbleCorners: pd.chatBubbleCorners)
        var updates: [ListViewUpdateItem] = []
        for (index, message) in shown.reversed().enumerated() {
            updates.append(ListViewUpdateItem(index: index, previousIndex: index, item: self.makeItem(message: message), directionHint: nil))
        }
        if updates.isEmpty { return }
        self.list.transaction(deleteIndices: [], insertIndicesAndItems: [], updateIndicesAndItems: updates, options: [.Synchronous, .LowLatency], scrollToItem: nil, updateSizeAndInsets: nil, stationaryItemRange: nil, updateOpaqueState: nil, completion: { _ in })
    }

    private func makeItem(message: EngineMessage) -> ListViewItem {
        let pd = self.presentationData
        return self.context.sharedContext.makeChatMessagePreviewItem(
            context: self.context,
            messages: [message],
            theme: pd.theme,
            strings: pd.strings,
            wallpaper: pd.chatWallpaper,
            fontSize: pd.chatFontSize,
            chatBubbleCorners: pd.chatBubbleCorners,
            dateTimeFormat: pd.dateTimeFormat,
            nameOrder: pd.nameDisplayOrder,
            forcedResourceStatus: nil,
            tapMessage: nil,
            clickThroughMessage: nil,
            backgroundNode: self.background,
            availableReactions: nil,
            accountPeer: nil,
            isCentered: false,
            isPreview: false,
            isStandalone: false,
            rank: nil,
            rankRole: nil,
            isGiftMessageComposerPreview: false,
            activateGiftMessageInput: nil
        )
    }

    func layout(_ layout: ContainerViewLayout, navigationHeight: CGFloat, transition: ContainedViewLayoutTransition) {
        let size = layout.size

        transition.updateFrame(node: self.background, frame: CGRect(origin: CGPoint(), size: size))
        self.background.updateLayout(size: size, displayMode: .aspectFill, transition: transition)

        self.list.bounds = CGRect(origin: CGPoint(), size: size)
        self.list.position = CGPoint(x: size.width / 2.0, y: size.height / 2.0)

        let bottom = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        let insets = UIEdgeInsets(top: bottom + 8.0, left: layout.safeInsets.left, bottom: navigationHeight + 4.0, right: layout.safeInsets.right)
        let (duration, curve) = listViewAnimationDurationAndCurve(transition: transition)
        self.list.transaction(deleteIndices: [], insertIndicesAndItems: [], updateIndicesAndItems: [], options: [.Synchronous, .LowLatency], scrollToItem: nil, updateSizeAndInsets: ListViewUpdateSizeAndInsets(size: size, insets: insets, duration: duration, curve: curve), stationaryItemRange: nil, updateOpaqueState: nil, completion: { _ in })

        if !hasLayout {
            hasLayout = true
            insertPending()
        }
    }
}
