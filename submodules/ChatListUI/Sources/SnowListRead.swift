import Foundation
import AccountContext
import TelegramCore

func snowReadHiddenChats(context: AccountContext, view: EngineChatList, mode: ChatListNodeMode, chatListLocation: ChatListControllerLocation) {
    guard case .chatList = mode, case .chatList = chatListLocation else { return }
    for item in view.items {
        guard item.threadData == nil, case .chatList = item.index, let counters = item.readCounters, counters.count > 0, !counters.markedUnread else { continue }
        guard let top = item.messages.max(by: { $0.index < $1.index }) else { continue }
        snowReadHiddenUnread(account: context.account, topMessage: top._asMessage(), unreadCount: counters.count)
    }
}
