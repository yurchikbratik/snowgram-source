import Foundation
import UIKit
import SnowChat

private let darkColor = UIColor(red: 1.0, green: 0.62, blue: 0.0, alpha: 1.0)
private let lightColor = UIColor(red: 0.78, green: 0.31, blue: 0.0, alpha: 1.0)

public func chatMarked(_ text: NSAttributedString, dark: Bool, incoming: Bool) -> NSAttributedString {
    guard text.length > 0, let regex = ChatSlova.mark.regex else {
        return text
    }
    let matches = regex.matches(in: text.string, options: [], range: NSRange(location: 0, length: text.length))
    if matches.isEmpty {
        return text
    }
    let color: UIColor? = dark ? darkColor : (incoming ? lightColor : nil)
    let out = NSMutableAttributedString(attributedString: text)
    for m in matches.lazy.filter({ $0.range.length > 0 }).prefix(60) {
        if let color {
            out.addAttribute(.foregroundColor, value: color, range: m.range)
        }
        out.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: m.range)
    }
    return out
}
