import Foundation

enum APIError: LocalizedError {
    case httpError(statusCode: Int, body: String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .httpError(let code, let body):
            return "HTTP \(code): \(body)"
        case .invalidResponse:
            return "Invalid response from server"
        }
    }
}

@MainActor @Observable
class APIService {
    let baseURL = URL(string: "http://localhost:3001")!
    var sessionId: String = "demo-001"

    private func makeRequest(path: String, method: String = "GET", body: Data? = nil) -> URLRequest {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(sessionId, forHTTPHeaderField: "x-session-user")
        request.httpBody = body
        return request
    }

    private func perform(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw APIError.httpError(statusCode: httpResponse.statusCode, body: body)
        }
        return data
    }

    func getState() async throws -> SessionState {
        let request = makeRequest(path: "state")
        let data = try await perform(request)
        return try JSONDecoder().decode(SessionState.self, from: data)
    }

    func postItem(_ item: CanvasItem) async throws {
        let body = try JSONEncoder().encode(item)
        let request = makeRequest(path: "canvas/items", method: "POST", body: body)
        _ = try await perform(request)
    }

    func deleteItem(id: String) async throws {
        let request = makeRequest(path: "canvas/items/\(id)", method: "DELETE")
        _ = try await perform(request)
    }

    func infer(input: String, context: String? = nil) async throws {
        struct InferBody: Encodable {
            let input: String
            let context: String?
        }
        let body = try JSONEncoder().encode(InferBody(input: input, context: context))
        let request = makeRequest(path: "infer", method: "POST", body: body)
        _ = try await perform(request)
    }

    func analyzeItem(itemId: String, type: String, content: String, userGoal: String = "general research") async throws {
        struct AnalyzeBody: Encodable {
            let item_id: String
            let type: String
            let content: String
            let user_goal: String
        }
        let body = try JSONEncoder().encode(AnalyzeBody(item_id: itemId, type: type, content: content, user_goal: userGoal))
        let request = makeRequest(path: "analyze/item", method: "POST", body: body)
        _ = try await perform(request)
    }

    func patchState(body: [String: Any]) async throws {
        let jsonData = try JSONSerialization.data(withJSONObject: body)
        let request = makeRequest(path: "state", method: "PATCH", body: jsonData)
        _ = try await perform(request)
    }
}
