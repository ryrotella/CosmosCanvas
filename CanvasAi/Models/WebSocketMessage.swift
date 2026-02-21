import Foundation

// All message types the backend can send over WebSocket
enum WebSocketMessage {
    case state(SessionState)
    case ambientLabel(text: String)
    case canvasTag(itemId: String, tags: [String])
    case canvasAnnotate(itemId: String, note: String)
    case canvasGroup(groupId: String, itemIds: [String], label: String)
    case canvasConnect(fromItemId: String, toItemId: String, label: String, strength: String)
    case canvasRearrange(moves: [Move], reason: String)
    case canvasOverview(themes: [String], insights: [String], suggestions: [String])
    case canvasCardResponse(itemId: String, response: String)
    case canvasIntelligence(itemId: String, intelligence: CanvasItem.ItemIntelligence)
    case unknown

    struct Move: Codable {
        let itemId: String
        let x: Double
        let y: Double

        enum CodingKeys: String, CodingKey {
            case itemId = "item_id"
            case x, y
        }
    }
}

struct SessionState: Codable {
    let sessionId: String?
    let canvasItems: [CanvasItem]
    let connections: [Connection]
    let overview: Overview
    let userProfile: UserProfile?
    let recentInputs: [String]?

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case canvasItems = "canvas_items"
        case connections
        case overview
        case userProfile = "user_profile"
        case recentInputs = "recent_inputs"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = try container.decodeIfPresent(String.self, forKey: .sessionId)
        canvasItems = try container.decodeIfPresent([CanvasItem].self, forKey: .canvasItems) ?? []
        connections = try container.decodeIfPresent([Connection].self, forKey: .connections) ?? []
        overview = try container.decodeIfPresent(Overview.self, forKey: .overview) ?? .empty
        userProfile = try container.decodeIfPresent(UserProfile.self, forKey: .userProfile)
        recentInputs = try container.decodeIfPresent([String].self, forKey: .recentInputs)
    }
}

struct UserProfile: Codable {
    var inferredTravelStyle: String?
    var budgetSensitivity: String?

    enum CodingKeys: String, CodingKey {
        case inferredTravelStyle = "inferred_travel_style"
        case budgetSensitivity = "budget_sensitivity"
    }
}

// MARK: - Manual Decodable for WebSocketMessage

extension WebSocketMessage {
    private struct TypeWrapper: Decodable {
        let type: String
    }

    static func decode(from data: Data) -> WebSocketMessage? {
        guard let wrapper = try? JSONDecoder().decode(TypeWrapper.self, from: data) else {
            return nil
        }

        switch wrapper.type {
        case "state":
            struct StatePayload: Decodable {
                let data: SessionState
            }
            guard let payload = try? JSONDecoder().decode(StatePayload.self, from: data) else { return nil }
            return .state(payload.data)

        case "ambient:label":
            struct AmbientPayload: Decodable {
                let text: String
            }
            guard let payload = try? JSONDecoder().decode(AmbientPayload.self, from: data) else { return nil }
            return .ambientLabel(text: payload.text)

        case "canvas:tag":
            struct TagPayload: Decodable {
                let item_id: String
                let tags: [String]
            }
            guard let payload = try? JSONDecoder().decode(TagPayload.self, from: data) else { return nil }
            return .canvasTag(itemId: payload.item_id, tags: payload.tags)

        case "canvas:annotate":
            struct AnnotatePayload: Decodable {
                let item_id: String
                let note: String
            }
            guard let payload = try? JSONDecoder().decode(AnnotatePayload.self, from: data) else { return nil }
            return .canvasAnnotate(itemId: payload.item_id, note: payload.note)

        case "canvas:group":
            struct GroupPayload: Decodable {
                let group_id: String
                let item_ids: [String]
                let label: String
            }
            guard let payload = try? JSONDecoder().decode(GroupPayload.self, from: data) else { return nil }
            return .canvasGroup(groupId: payload.group_id, itemIds: payload.item_ids, label: payload.label)

        case "canvas:connect":
            struct ConnectPayload: Decodable {
                let from_item_id: String
                let to_item_id: String
                let label: String
                let strength: String?
            }
            guard let payload = try? JSONDecoder().decode(ConnectPayload.self, from: data) else { return nil }
            return .canvasConnect(fromItemId: payload.from_item_id, toItemId: payload.to_item_id, label: payload.label, strength: payload.strength ?? "subtle")

        case "canvas:rearrange":
            struct RearrangePayload: Decodable {
                let moves: [Move]
                let reason: String
            }
            guard let payload = try? JSONDecoder().decode(RearrangePayload.self, from: data) else { return nil }
            return .canvasRearrange(moves: payload.moves, reason: payload.reason)

        case "canvas:overview":
            struct OverviewPayload: Decodable {
                let themes: [String]?
                let insights: [String]?
                let suggestions: [String]?
            }
            guard let payload = try? JSONDecoder().decode(OverviewPayload.self, from: data) else { return nil }
            return .canvasOverview(themes: payload.themes ?? [], insights: payload.insights ?? [], suggestions: payload.suggestions ?? [])

        case "canvas:card_response":
            struct CardResponsePayload: Decodable {
                let item_id: String
                let response: String
            }
            guard let payload = try? JSONDecoder().decode(CardResponsePayload.self, from: data) else { return nil }
            return .canvasCardResponse(itemId: payload.item_id, response: payload.response)

        case "canvas:intelligence":
            struct IntelPayload: Decodable {
                let item_id: String
                let intelligence: CanvasItem.ItemIntelligence
            }
            guard let payload = try? JSONDecoder().decode(IntelPayload.self, from: data) else { return nil }
            return .canvasIntelligence(itemId: payload.item_id, intelligence: payload.intelligence)

        default:
            return .unknown
        }
    }
}
