import Foundation
import Postbox

public final class SnowgramDeletedMessageAttribute: MessageAttribute {
    public let deletedAt: Int32

    public init(deletedAt: Int32) {
        self.deletedAt = deletedAt
    }

    required public init(decoder: PostboxDecoder) {
        self.deletedAt = decoder.decodeInt32ForKey("d", orElse: 0)
    }

    public func encode(_ encoder: PostboxEncoder) {
        encoder.encodeInt32(self.deletedAt, forKey: "d")
    }
}

public final class SnowgramEditVersionsAttribute: MessageAttribute {
    public let versions: [(date: Int32, text: String)]
    public let entities: [[MessageTextEntity]]

    public init(versions: [(date: Int32, text: String)], entities: [[MessageTextEntity]] = []) {
        self.versions = versions
        self.entities = entities
    }

    required public init(decoder: PostboxDecoder) {
        let dates = decoder.decodeInt32ArrayForKey("d")
        let texts = decoder.decodeStringArrayForKey("t")
        var versions: [(date: Int32, text: String)] = []
        for i in 0 ..< min(dates.count, texts.count) {
            versions.append((date: dates[i], text: texts[i]))
        }
        self.versions = versions
        var entities: [[MessageTextEntity]] = []
        for i in 0 ..< versions.count {
            let list: [MessageTextEntity] = decoder.decodeObjectArrayWithDecoderForKey("e\(i)")
            entities.append(list)
        }
        self.entities = entities
    }

    public func encode(_ encoder: PostboxEncoder) {
        encoder.encodeInt32Array(self.versions.map { $0.date }, forKey: "d")
        encoder.encodeStringArray(self.versions.map { $0.text }, forKey: "t")
        for i in 0 ..< self.versions.count where i < self.entities.count && !self.entities[i].isEmpty {
            encoder.encodeObjectArray(self.entities[i], forKey: "e\(i)")
        }
    }
}

public extension Message {
    var udlDeletedAt: Int32? {
        for attribute in self.attributes {
            if let attribute = attribute as? SnowgramDeletedMessageAttribute {
                return attribute.deletedAt
            }
        }
        return nil
    }

    var udlVersions: [(date: Int32, text: String)] {
        for attribute in self.attributes {
            if let attribute = attribute as? SnowgramEditVersionsAttribute {
                return attribute.versions
            }
        }
        return []
    }

    var udlVersionEntities: [[MessageTextEntity]] {
        for attribute in self.attributes {
            if let attribute = attribute as? SnowgramEditVersionsAttribute {
                var result = Array(attribute.entities.prefix(attribute.versions.count))
                while result.count < attribute.versions.count {
                    result.append([])
                }
                return result
            }
        }
        return []
    }
}

func udlMergeAttributes(previous: [MessageAttribute], updated: inout [MessageAttribute]) {
    for attribute in previous {
        if attribute is SnowgramDeletedMessageAttribute, !updated.contains(where: { $0 is SnowgramDeletedMessageAttribute }) {
            updated.append(attribute)
        } else if attribute is SnowgramEditVersionsAttribute, !updated.contains(where: { $0 is SnowgramEditVersionsAttribute }) {
            updated.append(attribute)
        }
    }
}
