import Foundation
import UIKit

public func snowFlag(_ flag: String) -> UIImage? {
    if flag.isEmpty { return nil }
    let side: CGFloat = 24.0
    let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
        let text = NSAttributedString(string: flag, attributes: [.font: UIFont.systemFont(ofSize: 20.0)])
        let size = text.size()
        text.draw(at: CGPoint(x: (side - size.width) / 2.0, y: (side - size.height) / 2.0))
    }
    return image.withRenderingMode(.alwaysOriginal)
}
