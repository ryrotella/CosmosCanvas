import Foundation

struct Overview: Codable, Equatable {
    var themes: [String]
    var insights: [String]
    var suggestions: [String]

    static let empty = Overview(themes: [], insights: [], suggestions: [])

    var hasContent: Bool {
        !themes.isEmpty || !insights.isEmpty || !suggestions.isEmpty
    }
}
