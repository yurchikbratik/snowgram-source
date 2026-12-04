import Foundation
import Postbox
import SnowSettings

func udlAttributesKeepingVersion(previous: Message, updatedText: String, attributes: [MessageAttribute]) -> [MessageAttribute] {
    if previous.text == updatedText || !SnowSettings.shared.udlPravki {
        return attributes
    }
    var updated = attributes
    var versions = previous.udlVersions
    var entities = previous.udlVersionEntities
    versions.append((date: previous.editedTime ?? previous.timestamp, text: previous.text))
    entities.append(previous.textEntitiesAttribute?.entities ?? [])
    let extra = versions.count - 50
    if extra > 0 {
        versions.removeFirst(extra)
        entities.removeFirst(min(extra, entities.count))
    }
    updated.removeAll(where: { $0 is SnowgramEditVersionsAttribute })
    updated.append(SnowgramEditVersionsAttribute(versions: versions, entities: entities))
    return updated
}

func udlWithVersion(previous: Message, updated: StoreMessage) -> StoreMessage {
    if previous.text == updated.text || !SnowSettings.shared.udlPravki {
        return updated
    }
    return updated.withUpdatedAttributes(udlAttributesKeepingVersion(previous: previous, updatedText: updated.text, attributes: updated.attributes))
}

func udlWithVersions(transaction: Transaction, messages: [StoreMessage]) -> [StoreMessage] {
    if !SnowSettings.shared.udlPravki {
        return messages
    }
    return messages.map { message in
        guard case let .Id(id) = message.id, let previous = transaction.getMessage(id) else {
            return message
        }
        return udlWithVersion(previous: previous, updated: message)
    }
}
