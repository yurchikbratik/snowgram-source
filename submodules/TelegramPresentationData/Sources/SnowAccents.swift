import Foundation
import UIKit
import Display

private func readable(_ color: UIColor) -> UIColor? {
    if color.alpha.isZero || color.lightness <= 0.82 { return nil }
    let hsb = color.hsb
    return UIColor(hue: hsb.0, saturation: min(1.0, hsb.1 * 1.1), brightness: min(hsb.2, 0.6), alpha: color.alpha)
}

func snowReadableAccents(_ theme: PresentationTheme) -> PresentationTheme {
    if theme.overallDarkAppearance { return theme }
    let tabBar = theme.rootController.tabBar
    let bar = theme.rootController.navigationBar
    let listAccent = readable(theme.list.itemAccentColor)
    let icon = readable(tabBar.selectedIconColor)
    let text = readable(tabBar.selectedTextColor)
    let button = readable(bar.buttonColor)
    let barAccent = readable(bar.accentTextColor)
    if listAccent == nil && icon == nil && text == nil && button == nil && barAccent == nil { return theme }
    let root = theme.rootController.withUpdated(
        tabBar: tabBar.withUpdated(selectedIconColor: icon ?? tabBar.selectedIconColor, selectedTextColor: text ?? tabBar.selectedTextColor),
        navigationBar: bar.withUpdated(buttonColor: button ?? bar.buttonColor, accentTextColor: barAccent ?? bar.accentTextColor)
    )
    let list = listAccent.flatMap { theme.list.withUpdated(itemAccentColor: $0) } ?? theme.list
    return PresentationTheme(name: theme.name, index: theme.index, referenceTheme: theme.referenceTheme, overallDarkAppearance: theme.overallDarkAppearance, intro: theme.intro, passcode: theme.passcode, rootController: root, list: list, chatList: theme.chatList, chat: theme.chat, actionSheet: theme.actionSheet, contextMenu: theme.contextMenu, inAppNotification: theme.inAppNotification, chart: theme.chart, preview: theme.preview)
}
