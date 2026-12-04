import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ComponentFlow
import ComponentDisplayAdapters
import SparseItemGrid
import SegmentControlComponent
import PeerInfoPaneNode
import SnowProfUI
import SnowStrings

final class ProfOpenBox {
    var isActive = false
}

private func profStatus(_ status: Signal<PeerInfoStatusData?, NoError>, _ text: Signal<String?, NoError>, key: PeerInfoPaneKey) -> Signal<PeerInfoStatusData?, NoError> {
    return combineLatest(status, text)
    |> map { status, text -> PeerInfoStatusData? in
        if let text {
            return PeerInfoStatusData(text: text, isActivity: false, key: status?.key ?? key)
        }
        return status
    }
}

extension PeerInfoVisualMediaPaneNode {
    func profStatusSignal(_ status: Signal<PeerInfoStatusData?, NoError>) -> Signal<PeerInfoStatusData?, NoError> {
        let key: PeerInfoPaneKey
        switch contentType {
        case .photoOrVideo, .photo, .video: key = .media
        case .gifs: key = .gifs
        case .files: key = .files
        case .voiceAndVideoMessages: key = .voice
        case .music: key = .music
        }
        return profStatus(status, profStatusText.get(), key: key)
    }

    var profUsesWindow: Bool {
        profSwitch != nil || profSort != .date
    }

    var profSwitchHeight: CGFloat {
        profSwitch == nil ? 0.0 : 48.0
    }

    public var profShownTags: EngineMessage.Tags {
        if profSwitch != nil && peerId.namespace != Namespaces.Peer.SecretChat {
            return profRounds ? .roundVideo : .voice
        }
        return tagMaskForType(contentType)
    }

    func profSetupSwitch() {
        profRounds = profVoiceRounds
        profSwitchTheme = presentationData.theme
        profSwitch = ComponentView<Empty>()
    }

    func profLayoutSwitch(transition: ContainedViewLayoutTransition) {
        guard let comp = profSwitch, let theme = profSwitchTheme, let (size, topInset, sideInset, _, _, _, _, _, _, _) = currentParams else { return }
        let inset = sideInset + 16.0
        let switchSize = comp.update(
            transition: ComponentTransition(transition),
            component: AnyComponent(SegmentControlComponent(
                theme: theme,
                items: [
                    SegmentControlComponent.Item(id: AnyHashable(0), title: L("settings.roundVideos")),
                    SegmentControlComponent.Item(id: AnyHashable(1), title: L("chat.voiceMessages"))
                ],
                selectedId: AnyHashable(profRounds ? 0 : 1),
                fillWidth: true,
                action: { [weak self] id in
                    guard let self, let index = id.base as? Int else { return }
                    self.profSetRounds(index == 0)
                    self.profLayoutSwitch(transition: .immediate)
                }
            )),
            environment: {},
            containerSize: CGSize(width: max(1.0, size.width - inset * 2.0), height: 36.0)
        )
        guard let switchView = comp.view else { return }
        if switchView.superview == nil {
            self.view.addSubview(switchView)
        }
        transition.updateFrame(view: switchView, frame: CGRect(origin: CGPoint(x: inset, y: topInset - itemGrid.scrollingOffset + 6.0), size: switchSize))
        let selecting = chatControllerInteraction.selectionState != nil
        transition.updateAlpha(layer: switchView.layer, alpha: selecting ? 0.5 : 1.0)
        switchView.isUserInteractionEnabled = !selecting
    }

    func profScrollSwitch(topInset: CGFloat, transition: ContainedViewLayoutTransition) {
        guard let v = profSwitch?.view else { return }
        transition.updateFrame(view: v, frame: CGRect(origin: CGPoint(x: v.frame.minX, y: topInset - itemGrid.scrollingOffset + 6.0), size: v.frame.size))
    }

    private func profSetRounds(_ rounds: Bool) {
        if profRounds == rounds { return }
        profRounds = rounds
        profVoiceRounds = rounds
        requestHistoryAroundVisiblePosition(synchronous: true, reloadAtTop: true)
    }

    public func profSetSort(_ sort: ProfMediaSort) {
        if profSort == sort || profSwitch != nil { return }
        profSort = sort
        if sort == .date {
            profSortWindow?.stateUpdated = nil
            profSortWindow = nil
            profWindow = nil
            profOpen.isActive = false
            profStatusText.set(nil)
            isRequestingView = false
        }
        requestHistoryAroundVisiblePosition(synchronous: true, reloadAtTop: true)
    }

    func profStore(_ message: EngineMessage) {
        if profOpen.isActive {
            context.engine.messages.ensureMessagesAreLocallyAvailable(messages: [message])
        }
    }

    func profLoadHole() -> Signal<Never, NoError>? {
        guard let window = profWindow else { return nil }
        return Signal { subscriber in
            window.loadMore { subscriber.putCompletion() }
            return EmptyDisposable
        }
    }

    private func profMakeWindow(tags: EngineMessage.Tags, limit: Int, loadsAll: Bool, accept: @escaping (EngineMessage) -> Bool) -> ProfMediaWindow {
        let window = ProfMediaWindow(context: context, peerId: peerId, threadId: chatLocation.threadId, tags: tags, limit: limit, loadsAll: loadsAll, accept: accept)
        if peerId.namespace == Namespaces.Peer.SecretChat {
            window.start(local: listSource.state)
        } else {
            window.start(cached: loadsAll ? nil : listSource.state)
        }
        return window
    }

    private func profVoiceWindow(rounds: Bool) -> ProfMediaWindow {
        if let window = profVoiceWindows[rounds] { return window }
        let window = profMakeWindow(tags: rounds ? .roundVideo : .voice, limit: profVoiceLimit, loadsAll: false, accept: { profVoiceAccepts($0, rounds: rounds) })
        profVoiceWindows[rounds] = window
        return window
    }

    private func profCurrentWindow() -> ProfMediaWindow {
        if profSwitch != nil {
            let window = profVoiceWindow(rounds: profRounds)
            let _ = profVoiceWindow(rounds: !profRounds)
            return window
        }
        let tags = tagMaskForType(contentType)
        if let window = profSortWindow, window.tags == tags { return window }
        profSortWindow?.stateUpdated = nil
        let window = profMakeWindow(tags: tags, limit: profMediaSortLimit, loadsAll: true, accept: { _ in true })
        profSortWindow = window
        return window
    }

    private func profShowsItems(_ state: ProfMediaState) -> Bool {
        if state.messages.isEmpty { return false }
        return profSwitch != nil || !state.isLoading
    }

    func profRequestWindow(synchronous: Bool, reloadAtTop: Bool) {
        isRequestingView = false
        listDisposable.set(nil)
        let window = profCurrentWindow()
        if let previous = profWindow, previous !== window {
            previous.stateUpdated = nil
        }
        profWindow = window
        profOpen.isActive = true
        var showed = profShowsItems(window.state)
        window.stateUpdated = { [weak self, weak window] state in
            guard let self, let window, self.profWindow === window else { return }
            let shows = self.profShowsItems(state)
            let crossfade = !showed && shows
            showed = shows
            self.profApplyWindow(state, synchronous: false, crossfade: crossfade)
        }
        profApplyWindow(window.state, synchronous: synchronous, crossfade: reloadAtTop)
    }

    private func profApplyWindow(_ state: ProfMediaState, synchronous: Bool, crossfade: Bool) {
        let timezoneOffset = Int32(TimeZone.current.secondsFromGMT())
        var messages: [EngineMessage] = []
        var count = 0
        var headerText: String?
        var moreRow = false
        if profSwitch != nil {
            messages = state.messages
            if messages.isEmpty && state.isLoading {
                count = profMediaPlaceholders
            } else {
                moreRow = state.hasMore && !messages.isEmpty
                count = messages.count + (moreRow ? 1 : 0)
            }
            if messages.isEmpty && !state.isLoading && !state.hasMore {
                headerText = profRounds ? L("chat.noRound") : L("chat.noVoice")
            }
        } else if state.isLoading {
            count = profMediaPlaceholders
            headerText = profMediaProgress(state)
            profStatusText.set(headerText)
        } else {
            let pd = context.sharedContext.currentPresentationData.with { $0 }
            messages = profSorted(state.messages, sort: profSort, strings: pd.strings, nameOrder: pd.nameDisplayOrder)
            count = messages.count
            if messages.isEmpty {
                headerText = L("chat.nothingHere")
            } else if state.isCapped {
                headerText = profMediaCapped(messages.count)
            }
            profStatusText.set(state.isCapped ? headerText : nil)
        }
        let (mapped, holes) = profGridItems(messages, timezoneOffset: timezoneOffset, moreRow: moreRow)
        updateHistory(items: SparseItemGrid.Items(items: mapped, holeAnchors: holes, count: count, itemBinding: itemGridBinding, headerText: headerText, snapTopInset: true), synchronous: synchronous, crossfade: crossfade)
    }
}

extension PeerInfoMediaGridPaneNode {
    func profStatusSignal(_ status: Signal<PeerInfoStatusData?, NoError>) -> Signal<PeerInfoStatusData?, NoError> {
        return profStatus(status, profStatusText.get(), key: .media)
    }

    public var profShownTags: EngineMessage.Tags {
        tagMaskForType(contentType)
    }

    public func profSetSort(_ sort: ProfMediaSort) {
        if profSort == sort { return }
        let previous = profSort
        profSort = sort
        if previous != .date && sort != .date, let window = profWindow {
            if !window.state.isLoading { profApply(window.state) }
            return
        }
        scrollingArea.hideScroller()
        dataSource.reset()
        readyRowStarts.removeAll()
        _ = stateGate.release()
        _ = profGate.release()
        didReceiveState = false
        gridView.reloadData()
        gridView.scrollToTop(animated: false)
        if sort == .date {
            profWindow?.stateUpdated = nil
            profWindow = nil
            profStatusText.set(nil)
            subscribeToList()
        } else {
            profSubscribeWindow()
        }
    }

    func profStore(_ message: EngineMessage) {
        if profWindow != nil {
            context.engine.messages.ensureMessagesAreLocallyAvailable(messages: [message])
        }
    }

    func profApplyHeld() {
        if !isGridBusy, let state = profGate.release() { profApply(state) }
    }

    func profSubscribeWindow() {
        listGeneration += 1
        isLoadingHole = false
        listDisposable.set(nil)
        _ = profGate.release()
        profWindow?.stateUpdated = nil
        let window = ProfMediaWindow(context: context, peerId: peerId, threadId: chatLocation.threadId, tags: tagMaskForType(contentType), limit: profMediaSortLimit, loadsAll: true, accept: { _ in true })
        profWindow = window
        window.stateUpdated = { [weak self, weak window] state in
            guard let self, let window, self.profWindow === window else { return }
            if let state = self.profGate.offer(state, isBusy: self.isGridBusy) {
                self.profApply(state)
            }
        }
        if peerId.namespace == Namespaces.Peer.SecretChat {
            window.start(local: listSource.state)
        } else {
            window.start(cached: nil)
        }
        profApply(window.state)
    }

    private func profApply(_ state: ProfMediaState) {
        guard profSort != .date else { return }
        let messages: [EngineMessage]
        if state.isLoading {
            messages = []
            profStatusText.set(profMediaProgress(state))
        } else {
            messages = profSorted(state.messages, sort: profSort, strings: presentationData.strings, nameOrder: presentationData.nameDisplayOrder)
            profStatusText.set(state.isCapped ? profMediaCapped(messages.count) : nil)
        }
        readyRowStarts.removeAll()
        if let changes = dataSource.profUpdate(messages: messages, isLoading: state.isLoading) {
            gridView.apply(changes)
        }
        didReceiveState = true
        refreshVisibleCells(animated: false)
        revealReadyRows()
        updateScrollingArea()
        if !didSetReady {
            didSetReady = true
            ready.set(.single(true))
        }
    }
}
