import Foundation

struct Connection: Identifiable, Equatable {
    let id: String
    let fromId: String
    let toId: String
    let label: String
    let strength: Strength

    enum Strength: String, Codable {
        case strong, subtle
    }
}
