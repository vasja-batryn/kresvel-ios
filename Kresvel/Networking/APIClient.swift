import Foundation

nonisolated final class APIClient: Sendable {
    static let serverURLKey = "serverURL"
    static let defaultServerURL = "http://127.0.0.1:8000"

    private let fixedBaseURL: URL?
    private let fixedToken: String?
    private let session: URLSession

    init(baseURL: URL? = nil, token: String? = nil, session: URLSession = .shared) {
        self.fixedBaseURL = baseURL
        self.fixedToken = token
        self.session = session
    }

    var token: String {
        fixedToken ?? Keychain.read(Keychain.apiTokenAccount) ?? ""
    }

    var baseURL: URL {
        if let fixedBaseURL { return fixedBaseURL }
        let saved = UserDefaults.standard.string(forKey: Self.serverURLKey) ?? Self.defaultServerURL
        return URL(string: saved) ?? URL(string: Self.defaultServerURL)!
    }

    enum Connection { case ok, unauthorized, offline }

    func checkConnection(timeout: TimeInterval = 10) async -> Connection {
        do {
            _ = try await send("GET", "health", timeout: timeout)
            return .ok
        } catch APIError.unauthorized {
            return .unauthorized
        } catch {
            return .offline
        }
    }

    func isHealthy(timeout: TimeInterval = 10) async -> Bool {
        await checkConnection(timeout: timeout) == .ok
    }

    func chat(_ message: String, conversationId: String?) async throws -> ChatResponseDTO {
        let body = try encode(ChatRequestDTO(message: message, conversationId: conversationId))
        let data = try await send("POST", "agent/chat", body: body)
        return try decode(ChatResponseDTO.self, from: data)
    }

    @discardableResult
    func confirm(actionId: String, conversationId: String?, expenses: [NewExpenseDTO]? = nil) async throws -> ConfirmResultDTO {
        let body = try expenses.map { try encode(ConfirmBodyDTO(expenses: $0)) }
        let data = try await send("POST", "agent/actions/\(actionId)/confirm",
                                  query: conversationQuery(conversationId), body: body)
        return try decode(ConfirmResultDTO.self, from: data)
    }

    func uploadReceipt(_ file: Data, filename: String, mimeType: String) async throws -> PendingActionDTO {
        let data = try await upload(file, filename: filename, mimeType: mimeType, to: "receipts")
        return try decode(PendingActionDTO.self, from: data)
    }

    private func upload(_ file: Data, filename: String, mimeType: String, to path: String,
                        timeout: TimeInterval = 90) async throws -> Data {
        let boundary = "Kresvel-\(UUID().uuidString)"
        var body = Data()
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".utf8))
        body.append(Data("Content-Type: \(mimeType)\r\n\r\n".utf8))
        body.append(file)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        return try await send("POST", path, body: body,
                              contentType: "multipart/form-data; boundary=\(boundary)", timeout: timeout)
    }

    func balance() async throws -> BalanceDTO {
        try decode(BalanceDTO.self, from: try await send("GET", "balance"))
    }

    func incomes() async throws -> [IncomeDTO] {
        try decode([IncomeDTO].self, from: try await send("GET", "incomes"))
    }

    func addIncome(_ income: ProposedIncomeDTO) async throws {
        struct Body: Encodable { let title: String; let amount: Decimal; let currency: String; let kind: String; let receivedOn: String }
        let body = Body(title: income.title, amount: income.amount, currency: income.currency,
                        kind: income.kind, receivedOn: APIDates.day(income.receivedOn))
        _ = try await send("POST", "incomes", body: try encode(body))
    }

    func deleteIncome(id: Int) async throws {
        _ = try await send("DELETE", "incomes/\(id)")
    }

    func goals() async throws -> GoalsDTO {
        try decode(GoalsDTO.self, from: try await send("GET", "goals"))
    }

    func addGoal(title: String, target: Decimal, deadline: Date?) async throws {
        struct Body: Encodable { let title: String; let target: Decimal; let deadline: String? }
        _ = try await send("POST", "goals", body: try encode(Body(title: title, target: target,
                                                                   deadline: deadline.map(APIDates.day))))
    }

    func deposit(goalId: Int, amount: Decimal) async throws -> GoalsDTO {
        struct Body: Encodable { let amount: Decimal }
        return try decode(GoalsDTO.self, from: try await send("POST", "goals/\(goalId)/deposits",
                                                               body: try encode(Body(amount: amount))))
    }

    func deleteGoal(id: Int) async throws {
        _ = try await send("DELETE", "goals/\(id)")
    }

    func prices() async throws -> PricesDTO {
        try decode(PricesDTO.self, from: try await send("GET", "prices", timeout: 120))
    }

    func latestReview() async throws -> MonthlyReviewDTO? {
        try decode(MonthlyReviewDTO?.self, from: try await send("GET", "reviews/latest", timeout: 120))
    }

    func review(month: String, refresh: Bool = false) async throws -> MonthlyReviewDTO {
        let query = refresh ? [URLQueryItem(name: "refresh", value: "true")] : []
        return try decode(MonthlyReviewDTO.self, from: try await send("GET", "reviews/\(month)", query: query, timeout: 120))
    }

    func me() async throws -> MeDTO {
        try decode(MeDTO.self, from: try await send("GET", "me"))
    }

    func partner() async throws -> PartnerDTO? {
        try decode(PartnerDTO?.self, from: try await send("GET", "partner"))
    }

    func invitePartner(name: String, ownerName: String) async throws -> PartnerInviteDTO {
        struct Body: Encodable { let name: String; let ownerName: String }
        return try decode(PartnerInviteDTO.self, from: try await send("POST", "partner",
                                                                     body: try encode(Body(name: name, ownerName: ownerName))))
    }

    func revokePartner() async throws {
        _ = try await send("DELETE", "partner")
    }

    func shared(month: String? = nil) async throws -> SharedOverviewDTO {
        let query = month.map { [URLQueryItem(name: "month", value: $0)] } ?? []
        return try decode(SharedOverviewDTO.self, from: try await send("GET", "shared", query: query))
    }

    func addShared(item: String, amount: Decimal, currency: String, category: String, spentOn: Date,
                   paidByMe: Bool, mySharePercent: Int) async throws -> SharedOverviewDTO {
        struct Body: Encodable {
            let item: String; let amount: Decimal; let currency: String; let category: String
            let spentOn: String; let paidByMe: Bool; let mySharePercent: Int
        }
        let body = Body(item: item, amount: amount, currency: currency, category: category,
                        spentOn: APIDates.day(spentOn), paidByMe: paidByMe, mySharePercent: mySharePercent)
        return try decode(SharedOverviewDTO.self, from: try await send("POST", "shared", body: try encode(body)))
    }

    func deleteShared(id: Int) async throws {
        _ = try await send("DELETE", "shared/\(id)")
    }

    func settleShared() async throws {
        _ = try await send("POST", "shared/settle")
    }

    func setSharedBudget(_ limit: Decimal?) async throws {
        struct Body: Encodable { let limit: Decimal? }
        _ = try await send("PUT", "shared/budget", body: try encode(Body(limit: limit)))
    }

    nonisolated struct BackupInfo: Decodable { let count: Int; let last: String?; let keep: Int }
    nonisolated struct RestoreResult: Decodable { let expenses: Int; let previousSavedAs: String }

    func backupInfo() async throws -> BackupInfo {
        try decode(BackupInfo.self, from: try await send("GET", "backup/info"))
    }

    func downloadBackup() async throws -> URL {
        let data = try await send("GET", "backup", timeout: 180)
        let stamp = Date.now.formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory.appending(path: "kresvel-\(stamp).db")
        try data.write(to: url, options: .atomic)
        return url
    }

    func restoreBackup(_ file: Data, filename: String) async throws -> RestoreResult {
        let data = try await upload(file, filename: filename, mimeType: "application/vnd.sqlite3",
                                    to: "backup/restore", timeout: 180)
        return try decode(RestoreResult.self, from: data)
    }

    func cards() async throws -> [LoyaltyCardDTO] {
        try decode([LoyaltyCardDTO].self, from: try await send("GET", "cards"))
    }

    func addCard(_ card: NewCardDTO) async throws {
        _ = try await send("POST", "cards", body: try encode(card))
    }

    func cardUsed(id: Int) async throws {
        _ = try await send("POST", "cards/\(id)/used")
    }

    func deleteCard(id: Int) async throws {
        _ = try await send("DELETE", "cards/\(id)")
    }

    func uploadStatement(_ file: Data, filename: String) async throws -> ImportDTO {
        let data = try await upload(file, filename: filename, mimeType: "text/csv", to: "imports", timeout: 240)
        return try decode(ImportDTO.self, from: data)
    }

    func confirmImport(id: String, rows: [(index: Int, category: ExpenseCategory?)]) async throws -> Int {
        struct Pick: Encodable { let index: Int; let category: String? }
        struct Body: Encodable { let rows: [Pick] }
        struct Result: Decodable { let saved: Int }
        let body = Body(rows: rows.map { Pick(index: $0.index, category: $0.category?.rawValue) })
        let data = try await send("POST", "imports/\(id)/confirm", body: try encode(body))
        return try decode(Result.self, from: data).saved
    }

    func cancel(actionId: String, conversationId: String?) async throws {
        _ = try await send("POST", "agent/actions/\(actionId)/cancel", query: conversationQuery(conversationId))
    }

    func expenses(from: Date? = nil, to: Date? = nil, category: ExpenseCategory? = nil,
                  receiptId: Int? = nil, limit: Int = 100) async throws -> [Expense] {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let receiptId { query.append(URLQueryItem(name: "receipt_id", value: String(receiptId))) }
        if let from { query.append(URLQueryItem(name: "date_from", value: APIDates.day(from))) }
        if let to { query.append(URLQueryItem(name: "date_to", value: APIDates.day(to))) }
        if let category { query.append(URLQueryItem(name: "category", value: category.rawValue)) }
        let data = try await send("GET", "expenses", query: query)
        return try decode([Expense].self, from: data)
    }

    func expensePage(from: Date, to: Date, categories: Set<ExpenseCategory>, currency: String?,
                     search: String, offset: Int, limit: Int) async throws -> ExpensePage {
        var query = [URLQueryItem(name: "date_from", value: APIDates.day(from)),
                     URLQueryItem(name: "date_to", value: APIDates.day(to)),
                     URLQueryItem(name: "offset", value: String(offset)),
                     URLQueryItem(name: "limit", value: String(limit))]
        query += categories.map { URLQueryItem(name: "category", value: $0.rawValue) }
        if let currency { query.append(URLQueryItem(name: "currency", value: currency)) }
        let search = search.trimmingCharacters(in: .whitespaces)
        if !search.isEmpty { query.append(URLQueryItem(name: "search", value: search)) }

        let (data, response) = try await sendWithResponse("GET", "expenses", query: query)
        let items = try decode([Expense].self, from: data)
        let totalCount = response.value(forHTTPHeaderField: "X-Total-Count").flatMap(Int.init) ?? items.count
        let total = response.value(forHTTPHeaderField: "X-Total-Base").flatMap { Decimal(string: $0) } ?? 0
        return ExpensePage(items: items, totalCount: totalCount, total: total)
    }

    func deleteExpense(id: Int) async throws {
        _ = try await send("DELETE", "expenses/\(id)")
    }

    func createExpense(_ draft: NewExpenseDTO, idempotencyKey: String? = nil) async throws -> Expense {
        let headers = idempotencyKey.map { ["Idempotency-Key": $0] } ?? [:]
        let data = try await send("POST", "expenses", body: try encode(draft), headers: headers)
        guard let saved = try decode([Expense].self, from: data).first else { throw APIError.badResponse }
        return saved
    }

    func expense(id: Int) async throws -> Expense {
        try decode(Expense.self, from: try await send("GET", "expenses/\(id)"))
    }

    func updateExpense(id: Int, _ patch: ExpensePatchDTO) async throws -> Expense {
        let data = try await send("PATCH", "expenses/\(id)", body: try encode(patch))
        return try decode(Expense.self, from: data)
    }

    func rules() async throws -> [RuleDTO] {
        try decode([RuleDTO].self, from: try await send("GET", "rules"))
    }

    func addRule(_ text: String) async throws -> RuleDTO {
        try decode(RuleDTO.self, from: try await send("POST", "rules", body: try encode(["text": text])))
    }

    func deleteRule(id: Int) async throws {
        _ = try await send("DELETE", "rules/\(id)")
    }

    func categories() async throws -> [CategoryDTO] {
        try decode([CategoryDTO].self, from: try await send("GET", "categories"))
    }

    func addCategory(_ category: NewCategoryDTO) async throws -> CategoryDTO {
        try decode(CategoryDTO.self, from: try await send("POST", "categories", body: try encode(category)))
    }

    func deleteCategory(key: String) async throws {
        _ = try await send("DELETE", "categories/\(key)")
    }

    func budgets() async throws -> [BudgetDTO] {
        try decode([BudgetDTO].self, from: try await send("GET", "budgets"))
    }

    func setBudget(category: ExpenseCategory, limit: Decimal, currency: String? = nil) async throws -> BudgetDTO {
        let body = try encode(BudgetInDTO(limit: limit, currency: currency))
        return try decode(BudgetDTO.self, from: try await send("PUT", "budgets/\(category.rawValue)", body: body))
    }

    func insights() async throws -> [InsightDTO] {
        try decode([InsightDTO].self, from: try await send("GET", "insights"))
    }

    func trips() async throws -> [TripDTO] {
        try decode([TripDTO].self, from: try await send("GET", "trips"))
    }

    func addTrip(_ trip: NewTripDTO) async throws -> TripDTO {
        try decode(TripDTO.self, from: try await send("POST", "trips", body: try encode(trip)))
    }

    func deleteTrip(id: Int) async throws {
        _ = try await send("DELETE", "trips/\(id)")
    }

    func tripExpenses(id: Int) async throws -> [Expense] {
        try decode([Expense].self, from: try await send("GET", "trips/\(id)/expenses"))
    }

    func removeFromTrip(tripId: Int, expenseId: Int) async throws {
        _ = try await send("DELETE", "trips/\(tripId)/expenses/\(expenseId)")
    }

    func debts() async throws -> DebtsDTO {
        try decode(DebtsDTO.self, from: try await send("GET", "debts"))
    }

    func settleDebts(person: String? = nil, debtId: Int? = nil) async throws {
        struct Body: Encodable { let person: String?; let debtId: Int? }
        _ = try await send("POST", "debts/settle", body: try encode(Body(person: person, debtId: debtId)))
    }

    func subscriptions() async throws -> SubscriptionsDTO {
        try decode(SubscriptionsDTO.self, from: try await send("GET", "subscriptions"))
    }

    func saveSubscription(_ subscription: SubscriptionInDTO) async throws {
        _ = try await send("POST", "subscriptions", body: try encode(subscription))
    }

    func deleteSubscription(id: Int) async throws {
        _ = try await send("DELETE", "subscriptions/\(id)")
    }

    func deleteBudget(category: ExpenseCategory) async throws {
        _ = try await send("DELETE", "budgets/\(category.rawValue)")
    }

    func settings() async throws -> SettingsDTO {
        try decode(SettingsDTO.self, from: try await send("GET", "settings"))
    }

    func updateSettings(_ settings: SettingsDTO) async throws -> SettingsDTO {
        try decode(SettingsDTO.self, from: try await send("PUT", "settings", body: try encode(settings)))
    }

    func receipts() async throws -> [ReceiptDTO] {
        try decode([ReceiptDTO].self, from: try await send("GET", "receipts"))
    }

    func receipt(id: Int) async throws -> ReceiptDTO {
        try decode(ReceiptDTO.self, from: try await send("GET", "receipts/\(id)"))
    }

    func receiptFile(id: Int) async throws -> Data {
        try await send("GET", "receipts/\(id)/file")
    }

    func updateReceipt(id: Int, _ patch: ReceiptPatchDTO) async throws -> ReceiptDTO {
        try decode(ReceiptDTO.self, from: try await send("PATCH", "receipts/\(id)", body: try encode(patch)))
    }

    private func conversationQuery(_ id: String?) -> [URLQueryItem] {
        id.map { [URLQueryItem(name: "conversation_id", value: $0)] } ?? []
    }

    private func send(_ method: String, _ path: String,
                      query: [URLQueryItem] = [], body: Data? = nil,
                      contentType: String = "application/json",
                      timeout: TimeInterval = 90, headers: [String: String] = [:]) async throws -> Data {
        try await sendWithResponse(method, path, query: query, body: body,
                                   contentType: contentType, timeout: timeout, headers: headers).data
    }

    private func sendWithResponse(_ method: String, _ path: String,
                                  query: [URLQueryItem] = [], body: Data? = nil,
                                  contentType: String = "application/json",
                                  timeout: TimeInterval = 90,
                                  headers: [String: String] = [:]) async throws -> (data: Data, response: HTTPURLResponse) {
        var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw APIError.badURL }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = timeout
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let token = token
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.httpBody = body
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.offline(error)
        }

        guard let http = response as? HTTPURLResponse else { throw APIError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            let detail = (try? JSONDecoder().decode(APIErrorBody.self, from: data))?.detail
            switch http.statusCode {
            case 401: throw APIError.unauthorized
            case 404: throw APIError.notFound(detail)
            case 410: throw APIError.expired(detail)
            case 422: throw APIError.unreadable(detail)
            default:  throw APIError.server(status: http.statusCode, detail: detail)
            }
        }
        return (data, http)
    }

    private func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return try encoder.encode(value)
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder.kresvel().decode(T.self, from: data)
        } catch {
            throw APIError.decoding(error)
        }
    }
}

nonisolated enum APIError: LocalizedError {
    case badURL
    case offline(Error)
    case badResponse
    case unauthorized
    case notFound(String?)
    case expired(String?)
    case unreadable(String?)
    case server(status: Int, detail: String?)
    case decoding(Error)

    var errorDescription: String? {
        switch self {
        case .badURL:                  "Неправильна адреса сервера. Перевір її в налаштуваннях."
        case .offline:                 "Немає зв'язку з сервером. Він запущений?"
        case .badResponse:             "Сервер відповів щось незрозуміле."
        case .unauthorized:            "Сервер не прийняв токен доступу. Перевір його в Налаштуваннях → Адреса сервера."
        case .notFound(let detail):    detail ?? "Не знайдено."
        case .expired(let detail):     detail ?? "Пропозиція застаріла, спитай агента ще раз."
        case .unreadable(let detail):  detail ?? "Сервер не зміг обробити дані."
        case .server(let status, let detail): detail ?? "Помилка сервера (\(status))."
        case .decoding(let error):     "Не вдалося розібрати відповідь сервера: \(error)"
        }
    }
}
