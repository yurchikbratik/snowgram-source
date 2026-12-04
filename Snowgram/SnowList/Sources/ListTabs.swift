/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import CoreGraphics
import SnowSettings

public enum ListTabs {
    private static var s: SnowSettings { SnowSettings.shared }

    public static var isCustom: Bool { s.tabsCustom }
    public static var barHidden: Bool { isCustom && s.tabsHidden }
    public static var contacts: Bool { isCustom && s.tabsContacts }
    public static var calls: Bool { !isCustom || s.tabsCalls }
    public static var news: Bool { !isCustom || s.tabsNews }
    public static var titles: Bool { !isCustom || s.tabsTitles }
    public static var search: Bool { isCustom && s.tabsSearch }
    public static var wide: Bool { isCustom && s.tabsWide }

    public static let widthRange = 50...100
    public static let heightRange = 85...150

    public static var widthFraction: Double? {
        guard isCustom, s.tabsWidth != 0 else { return nil }
        return Double(min(widthRange.upperBound, max(widthRange.lowerBound, s.tabsWidth))) / 100
    }

    public static var heightScale: Double {
        guard isCustom, s.tabsHeight != 0 else { return 1 }
        return Double(min(heightRange.upperBound, max(heightRange.lowerBound, s.tabsHeight))) / 100
    }

    public static var barExtraInset: CGFloat = 0

    public static func isTabsKey(_ key: String) -> Bool {
        key.hasPrefix("tabs")
    }

    public static func isSizeKey(_ key: String) -> Bool {
        key == "tabsWidth" || key == "tabsHeight"
    }
}
