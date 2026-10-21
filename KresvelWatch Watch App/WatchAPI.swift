import Foundation

nonisolated struct WatchChatResponse: Decodable, Hashable, Identifiable {
    let conversationId: String
    let reply: String
    let pendingActions: [Action]
    var id: String { conversationId + reply }

    nonisolated struct Action: Decodable, Hashable, Identifiable {
        let actionId: String
        let kind: String
        let preview: Preview
        var id: String { actionId }
    }

    nonisolated struct Preview: Decodable, Hashable {
        let expenses: [Line]?
        let incomes: [Line]?
    }

    nonisolated struct Line: Decodable, Hashable {
        let item: String?
        let title: String?
        let amount: Decimal
        let currency: String
        var name: String { item ?? title ?? "" }
    }
}

enum WatchAPIError: LocalizedError {
    case notConfigured, offline, status(Int)
    var errorDescription: String? {
        switch self {
        case .notConfigured: "Відкрий Kresvel на iPhone, і він передасть адресу сервера."
        case .offline: "Сервер не відповідає."
        case .status(let code): code == 401 ? "Токен не підходить. Відкрий Kresvel на iPhone." : "Помилка сервера (\(code))."
        }
    }
}

struct WatchAPI {
    private let connection = WatchConnection.shared

    func todayTotal() async throws -> Decimal {
        let day = Self.day(.now)
        let (_, response) = try await send("GET", "expenses", query: [URLQueryItem(name: "date_from", value: day),
                                                                       URLQueryItem(name: "date_to", value: day),
                                                                       URLQueryItem(name: "limit", value: "1")])
        return response.value(forHTTPHeaderField: "X-Total-Base").flatMap { Decimal(string: $0) } ?? 0
    }

    func chat(_ message: String) async throws -> WatchChatResponse {
        struct Body: Encodable { let message: String }
        let (data, _) = try await send("POST", "agent/chat", body: try JSONEncoder().encode(Body(message: message)), timeout: 90)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(WatchChatResponse.self, from: data)
    }

    func confirm(actionId: String, conversationId: String) async throws {
        _ = try await send("POST", "agent/actions/\(actionId)/confirm",
                           query: [URLQueryItem(name: "conversation_id", value: conversationId)])
    }

    private func send(_ method: String, _ path: String, query: [URLQueryItem] = [], body: Data? = nil,
                      timeout: TimeInterval = 20) async throws -> (Data, HTTPURLResponse) {
        guard let base = connection.serverURL, !connection.token.isEmpty else { throw WatchAPIError.notConfigured }
        var components = URLComponents(url: base.appending(path: path), resolvingAgainstBaseURL: false)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw WatchAPIError.notConfigured }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = timeout
        request.setValue("Bearer \(connection.token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let data: Data, response: URLResponse
        do { (data, response) = try await URLSession.shared.data(for: request) } catch { throw WatchAPIError.offline }
        guard let http = response as? HTTPURLResponse else { throw WatchAPIError.offline }
        guard (200..<300).contains(http.statusCode) else { throw WatchAPIError.status(http.statusCode) }
        return (data, http)
    }

    static func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: date)
    }

    static func format(_ value: Decimal, _ currency: String) -> String {
        value.formatted(.currency(code: currency).locale(Locale(identifier: "uk_UA")))
    }
}
