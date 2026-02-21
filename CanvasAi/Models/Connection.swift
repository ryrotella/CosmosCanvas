import Foundation

struct Connection: Identifiable, Equatable, Codable {
    let id: String
    let fromId: String
    let toId: String
    let label: String
    let strength: Strength

    enum Strength: String, Codable {
        case strong, subtle
    }

    enum CodingKeys: String, CodingKey {
        case id
        case fromId = "from_item_id"
        case toId = "to_item_id"
        case label
        case strength
    }

    init(id: String, fromId: String, toId: String, label: String, strength: Strength) {
        self.id = id
        self.fromId = fromId
        self.toId = toId
        self.label = label
        self.strength = strength
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        fromId = try container.decode(String.self, forKey: .fromId)
        toId = try container.decode(String.self, forKey: .toId)
        label = try container.decode(String.self, forKey: .label)
        strength = (try? container.decode(Strength.self, forKey: .strength)) ?? .subtle
    }
}
