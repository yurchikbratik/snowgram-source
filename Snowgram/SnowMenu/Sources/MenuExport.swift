import Foundation
import UIKit
import TelegramCore
import SnowStrings

public struct ExportEntry {
    public let author: String
    public let date: Date
    public let text: String
    public let out: Bool

    public init(author: String, date: Date, text: String, out: Bool) {
        self.author = author
        self.date = date
        self.text = text
        self.out = out
    }
}

public enum MenuExport {
    private static func df(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f
    }

    public static func summary(_ message: EngineMessage) -> String {
        var tags: [String] = []
        for media in message.effectiveMedia {
            if media is TelegramMediaImage {
                tags.append(L("udl.photo"))
            } else if let file = media as? TelegramMediaFile {
                if file.isVoice {
                    tags.append(L("udl.voiceMessage2"))
                } else if file.isInstantVideo {
                    tags.append(L("udl.videoMessage2"))
                } else if file.isSticker {
                    tags.append(L("udl.sticker"))
                } else if file.isAnimated {
                    tags.append("GIF")
                } else if file.isVideo {
                    tags.append(L("zvonok.video"))
                } else if file.isMusic {
                    tags.append(L("udl.music"))
                } else {
                    tags.append(L("udl.file") + (file.fileName.map { ": " + $0 } ?? ""))
                }
            } else if let poll = media as? TelegramMediaPoll {
                tags.append(L("udl.poll") + ": " + poll.text)
            } else if media is TelegramMediaMap {
                tags.append(L("udl.location"))
            } else if media is TelegramMediaContact {
                tags.append(L("udl.contact"))
            } else if media is TelegramMediaAction {
                tags.append(L("chat.serviceMessage"))
            }
        }
        if tags.isEmpty { return message.text }
        let prefix = tags.map { "[" + $0 + "]" }.joined(separator: " ")
        return message.text.isEmpty ? prefix : prefix + " " + message.text
    }

    public static func text(title: String, entries: [ExportEntry]) -> String {
        let f = df("yyyy-MM-dd HH:mm:ss")
        var out = title + "\n" + f.string(from: Date()) + "\n\n"
        for e in entries {
            out += "[" + f.string(from: e.date) + "] " + e.author + "\n" + e.text + "\n\n"
        }
        return out
    }

    public static func chatFile(title: String, entries: [ExportEntry]) -> URL? {
        let safe = String(title.map { $0.isLetter || $0.isNumber ? $0 : "_" }.prefix(40))
        return write(Data(text(title: title, entries: entries).utf8), "Snowgram_" + safe + "_" + df("yyyyMMdd_HHmmss").string(from: Date()) + ".txt")
    }

    public static func messageFile(text: String, id: Int32) -> URL? {
        write(Data(text.utf8), "Snowgram_message_" + df("yyyyMMdd_HHmmss").string(from: Date()) + "_\(id).txt")
    }

    public static func imageFile(_ image: UIImage) -> URL? {
        guard let data = image.pngData() else { return nil }
        return write(data, "Snowgram_message_" + df("yyyyMMdd_HHmmss").string(from: Date()) + ".png")
    }

    private static func write(_ data: Data, _ name: String) -> URL? {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(name)
        return (try? data.write(to: url, options: .atomic)) != nil ? url : nil
    }

    public static func image(_ e: ExportEntry, dark: Bool) -> UIImage? {
        let width: CGFloat = 720.0
        let margin: CGFloat = 24.0
        let pad: CGFloat = 14.0
        let maxBubble = width - margin * 2.0 - 60.0

        let background = dark ? UIColor(red: 0.07, green: 0.09, blue: 0.12, alpha: 1.0) : UIColor(red: 0.90, green: 0.92, blue: 0.95, alpha: 1.0)
        let incoming = dark ? UIColor(red: 0.17, green: 0.20, blue: 0.25, alpha: 1.0) : UIColor.white
        let outgoing = dark ? UIColor(red: 0.20, green: 0.36, blue: 0.55, alpha: 1.0) : UIColor(red: 0.85, green: 0.94, blue: 0.82, alpha: 1.0)
        let textColor = dark ? UIColor.white : UIColor.black
        let authorColor = dark ? UIColor(red: 0.45, green: 0.75, blue: 1.0, alpha: 1.0) : UIColor(red: 0.12, green: 0.45, blue: 0.80, alpha: 1.0)
        let timeColor = dark ? UIColor(white: 1.0, alpha: 0.5) : UIColor(white: 0.0, alpha: 0.45)

        let body = NSAttributedString(string: e.text, attributes: [.font: UIFont.systemFont(ofSize: 22.0), .foregroundColor: textColor])
        let rect = body.boundingRect(with: CGSize(width: maxBubble - pad * 2.0, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        let bodySize = CGSize(width: ceil(rect.width), height: ceil(rect.height))
        if bodySize.height <= 0.0 { return nil }
        let bubbleHeight = pad + 26.0 + bodySize.height + 24.0 + pad
        let total = margin + bubbleHeight + margin

        let format = UIGraphicsImageRendererFormat()
        format.scale = max(0.3, min(1.0, 16000.0 / total))
        format.opaque = true
        let time = df("yyyy-MM-dd HH:mm").string(from: e.date)
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: total), format: format).image { ctx in
            background.setFill()
            ctx.fill(CGRect(x: 0.0, y: 0.0, width: width, height: total))
            let bubbleWidth = min(maxBubble, max(bodySize.width, 220.0) + pad * 2.0)
            let b = CGRect(x: e.out ? width - margin - bubbleWidth : margin, y: margin, width: bubbleWidth, height: bubbleHeight)
            (e.out ? outgoing : incoming).setFill()
            UIBezierPath(roundedRect: b, cornerRadius: 18.0).fill()
            (e.author as NSString).draw(in: CGRect(x: b.minX + pad, y: b.minY + pad, width: bubbleWidth - pad * 2.0, height: 26.0), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 20.0), .foregroundColor: authorColor])
            body.draw(with: CGRect(x: b.minX + pad, y: b.minY + pad + 26.0, width: bubbleWidth - pad * 2.0, height: bodySize.height), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            (time as NSString).draw(in: CGRect(x: b.minX + pad, y: b.maxY - pad - 20.0, width: bubbleWidth - pad * 2.0, height: 20.0), withAttributes: [.font: UIFont.systemFont(ofSize: 16.0), .foregroundColor: timeColor])
        }
    }
}
