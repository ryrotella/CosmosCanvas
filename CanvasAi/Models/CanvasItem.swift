import Foundation
import CoreGraphics

struct CanvasItem: Identifiable, Equatable {
    let id: String
    var type: ItemType
    var content: String
    var position: CGPoint
    var tags: [String]
    var agentNote: String?
    var itemIntelligence: ItemIntelligence?
    var group: ItemGroup?
    var createdAt: String

    // Animation state (not persisted)
    var targetPosition: CGPoint?
    var isAnimating: Bool = false

    enum ItemType: String, Codable {
        case text, image, link, drawing
    }

    struct ItemGroup: Codable, Equatable {
        let id: String
        let label: String
    }

    struct ItemIntelligence: Codable, Equatable {
        var extractedEntities: [String]?
        var primaryTheme: String?
        var secondaryThemes: [String]?
        var implicitUserNeeds: [String]?
        var sentiment: String?
        var confidenceLevel: String?
        var spatialContext: String?
        var temporalSignals: [String]?
        var decisionFactors: [String]?

        enum CodingKeys: String, CodingKey {
            case extractedEntities = "extracted_entities"
            case primaryTheme = "primary_theme"
            case secondaryThemes = "secondary_themes"
            case implicitUserNeeds = "implicit_user_needs"
            case sentiment
            case confidenceLevel = "confidence_level"
            case spatialContext = "spatial_context"
            case temporalSignals = "temporal_signals"
            case decisionFactors = "decision_factors"
        }
    }

    static func == (lhs: CanvasItem, rhs: CanvasItem) -> Bool {
        lhs.id == rhs.id &&
        lhs.type == rhs.type &&
        lhs.content == rhs.content &&
        lhs.position == rhs.position &&
        lhs.tags == rhs.tags &&
        lhs.agentNote == rhs.agentNote &&
        lhs.itemIntelligence == rhs.itemIntelligence &&
        lhs.group == rhs.group
    }
}

// MARK: - Codable conformance with snake_case mapping

extension CanvasItem: Codable {
    enum CodingKeys: String, CodingKey {
        case id, type, content, position, tags
        case agentNote = "agent_note"
        case itemIntelligence = "item_intelligence"
        case group
        case createdAt = "created_at"
        // position comes as {x, y} — handled via PointCodable
        case x, y
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        type = try container.decode(ItemType.self, forKey: .type)
        content = try container.decodeIfPresent(String.self, forKey: .content) ?? ""
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        agentNote = try container.decodeIfPresent(String.self, forKey: .agentNote)
        itemIntelligence = try container.decodeIfPresent(ItemIntelligence.self, forKey: .itemIntelligence)
        group = try container.decodeIfPresent(ItemGroup.self, forKey: .group)
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt) ?? ""

        // Position can come as nested {x,y} object or as top-level x,y fields
        // Backend may send null x/y or empty position objects — treat as unpositioned
        if let posDict = try? container.decode(PointWrapper.self, forKey: .position) {
            position = CGPoint(x: posDict.x, y: posDict.y)
        } else if let nullablePos = try? container.decode(NullablePointWrapper.self, forKey: .position) {
            position = CGPoint(x: nullablePos.x ?? .nan, y: nullablePos.y ?? .nan)
        } else {
            let x = try container.decodeIfPresent(Double.self, forKey: .x) ?? .nan
            let y = try container.decodeIfPresent(Double.self, forKey: .y) ?? .nan
            position = CGPoint(x: x, y: y)
        }

        targetPosition = nil
        isAnimating = false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(type, forKey: .type)
        try container.encode(content, forKey: .content)
        try container.encode(PointWrapper(x: position.x, y: position.y), forKey: .position)
        try container.encode(tags, forKey: .tags)
        try container.encodeIfPresent(agentNote, forKey: .agentNote)
        try container.encodeIfPresent(itemIntelligence, forKey: .itemIntelligence)
        try container.encodeIfPresent(group, forKey: .group)
        try container.encode(createdAt, forKey: .createdAt)
    }
}

private struct PointWrapper: Codable {
    let x: Double
    let y: Double
}

private struct NullablePointWrapper: Codable {
    let x: Double?
    let y: Double?
}
