import Foundation

enum APIError: LocalizedError {
    case badURL
    case status(Int, String)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .badURL: return "Неверный адрес сервера"
        case .status(let code, let body): return "Сервер ответил \(code). \(body)"
        case .badResponse: return "Неожиданный ответ сервера"
        }
    }
}

/// Клиент REST API из API_CONTRACT.md (Yandex Cloud Functions).
struct APIClient {
    let baseURL: URL
    let token: String

    private func makeRequest(_ path: String, method: String, contentType: String? = nil) -> URLRequest {
        var req = URLRequest(url: baseURL.appendingPathComponent(path))
        req.httpMethod = method
        if !token.isEmpty { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let contentType { req.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        req.timeoutInterval = 60
        return req
    }

    private func check(_ data: Data, _ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw APIError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.status(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
    }

    /// POST /projects -> projectId
    func createProject(name: String, clientName: String, stats: RoomStats?) async throws -> String {
        struct Body: Encodable { let name: String; let clientName: String; let stats: RoomStats? }
        struct Reply: Decodable { let projectId: String }

        var req = makeRequest("projects", method: "POST", contentType: "application/json")
        req.httpBody = try JSONEncoder().encode(Body(name: name, clientName: clientName, stats: stats))
        let (data, resp) = try await URLSession.shared.data(for: req)
        try check(data, resp)
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { throw APIError.badResponse }
        return reply.projectId
    }

    /// PUT /projects/{id}/room — JSON комнаты (его читает Unity)
    func uploadRoom(projectId: String, json: Data) async throws {
        var req = makeRequest("projects/\(projectId)/room", method: "PUT", contentType: "application/json")
        req.httpBody = json
        let (data, resp) = try await URLSession.shared.data(for: req)
        try check(data, resp)
    }

    /// PUT /projects/{id}/model — USDZ (необязательно)
    func uploadModel(projectId: String, fileURL: URL) async throws {
        let req = makeRequest("projects/\(projectId)/model", method: "PUT", contentType: "model/vnd.usdz+zip")
        let (data, resp) = try await URLSession.shared.upload(for: req, fromFile: fileURL)
        try check(data, resp)
    }
}
