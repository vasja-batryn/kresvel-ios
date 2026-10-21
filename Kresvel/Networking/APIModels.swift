import Foundation

nonisolated struct ChatRequestDTO: Encodable {
    let message: String
    let conversationId: String?
}

nonisolated struct ChatResponseDTO: Decodable {
    let conversationId: String
    let reply: String
    let pendingActions: [PendingActionDTO]
    var report: ReportDTO?
    var choices: [String]?
    var afford: AffordDTO?
    var card: LoyaltyCardDTO?
}

nonisolated struct AffordDTO: Decodable, Hashable {
    let item: String?
    let price: Decimal
    let currency: String
    let priceBase: Decimal
    let baseCurrency: String
    let category: ExpenseCategory?
    let daysLeft: Int
    let subscriptionsDue: Due
    let budget: Budget?
    let usualMonth: Decimal?
    let spentThisMonth: Decimal?
    let verdict: Verdict

    enum Verdict: String, Decodable { case yes, tight, no, noBudget = "no_budget" }

    struct Due: Decodable, Hashable {
        let total: Decimal
        let count: Int
        let titles: [String]
    }

    struct Budget: Decodable, Hashable {
        let limit: Decimal
        let spent: Decimal
        let currency: String
        let price: Decimal
        let leftAfter: Decimal
        let projectedEnd: Decimal
    }
}

nonisolated struct ReportDTO: Decodable {
    let currency: String
    let category: ExpenseCategory?
    let bars: [Bar]
    let highlighted: Int?
    let stores: [Store]

    nonisolated struct Bar: Decodable {
        let label: String
        let value: Double
    }

    nonisolated struct Store: Decodable {
        let name: String
        let count: Int
        let total: Double
    }
}

nonisolated struct ExpenseSnapshotDTO: Decodable {
    let id: Int
    let item: String
    let amount: Decimal
    var quantity: Int?
    let currency: String
    let category: ExpenseCategory
    let merchant: String?
    let spentOn: Date
    let amountEur: Decimal?

    var expense: Expense {
        Expense(id: id, item: item, amount: amount, quantity: quantity ?? 1, currency: currency,
                category: category, merchant: merchant, spentOn: spentOn, amountEur: amountEur)
    }
}

nonisolated struct PendingActionDTO: Decodable {
    let actionId: String
    let preview: Preview

    nonisolated enum Preview {
        case save(SavePreviewDTO)
        case update(UpdatePreviewDTO)
        case delete(DeletePreviewDTO)
        case income(IncomePreviewDTO)
        case shared(SharedPreviewDTO)
    }

    private nonisolated enum CodingKeys: String, CodingKey {
        case actionId, kind, preview
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        actionId = try container.decode(String.self, forKey: .actionId)
        let kind = try container.decode(String.self, forKey: .kind)
        switch kind {
        case "save_expenses":
            preview = .save(try container.decode(SavePreviewDTO.self, forKey: .preview))
        case "update_expense":
            preview = .update(try container.decode(UpdatePreviewDTO.self, forKey: .preview))
        case "delete_expense":
            preview = .delete(try container.decode(DeletePreviewDTO.self, forKey: .preview))
        case "save_income":
            preview = .income(try container.decode(IncomePreviewDTO.self, forKey: .preview))
        case "save_shared":
            preview = .shared(try container.decode(SharedPreviewDTO.self, forKey: .preview))
        default:
            throw DecodingError.dataCorruptedError(forKey: .kind, in: container,
                                                   debugDescription: "Невідомий kind: \(kind)")
        }
    }
}

nonisolated struct ProposedExpenseDTO: Decodable {
    let item: String
    let amount: Decimal
    let quantity: Int
    let currency: String
    let category: ExpenseCategory
    let merchant: String?
    let spentOn: Date
}

nonisolated struct SavePreviewDTO: Decodable {
    let expenses: [ProposedExpenseDTO]
    let merchant: String?
    let receiptTotal: Decimal?
    let difference: Decimal?
    var debts: [DebtPreviewDTO]?
}

nonisolated struct DebtPreviewDTO: Decodable, Hashable {
    let person: String
    let amount: Decimal
    let currency: String
    let item: String
    var direction: String?
}

nonisolated struct TripDTO: Decodable, Hashable, Identifiable {
    let id: Int
    let title: String
    let currency: String
    let startOn: Date
    let endOn: Date
    let days: Int
    let isActive: Bool
    let dayNumber: Int?
    let count: Int
    let baseCurrency: String
    let totalBase: Decimal
    let totalLocal: Decimal
    let perDayBase: Decimal
    let byCategory: [CategoryTotalDTO]

    struct CategoryTotalDTO: Decodable, Hashable {
        let category: ExpenseCategory
        let total: Decimal
    }
}

nonisolated struct NewTripDTO: Encodable {
    let title: String
    let currency: String
    let startOn: String
    let endOn: String
}

nonisolated struct DebtDTO: Decodable, Hashable, Identifiable {
    let id: Int
    let person: String
    let amount: Decimal
    let currency: String
    let item: String
    let spentOn: Date
    let expenseId: Int?
    let direction: String

    var iOwe: Bool { direction == "i_owe" }
}

nonisolated struct PersonDebtsDTO: Decodable, Hashable, Identifiable {
    let person: String
    let totals: [String: Decimal]
    let items: [DebtDTO]

    var id: String { person }
}

nonisolated struct DebtsDTO: Decodable {
    let people: [PersonDebtsDTO]
}

nonisolated struct UpdatePreviewDTO: Decodable {
    let id: Int
    let item: String
    let changes: [String: Change]
    var note: String?
    var expense: ExpenseSnapshotDTO?

    nonisolated struct Change: Decodable {
        let old: String
        let new: String
    }
}

nonisolated struct DeletePreviewDTO: Decodable {
    let id: Int
    let item: String
    let amount: Decimal
    let currency: String
    let spentOn: Date
    let category: ExpenseCategory?
    let merchant: String?
    let amountEur: Decimal?
}

nonisolated struct APIErrorBody: Decodable {
    let detail: String
}

nonisolated struct NewExpenseDTO: Encodable {
    let item: String
    let amount: Decimal
    let quantity: Int
    let currency: String
    let category: String
    let merchant: String?
    let spentOn: String

    private nonisolated enum CodingKeys: String, CodingKey {
        case item, amount, quantity, currency, category, merchant, spentOn
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(item, forKey: .item)
        try c.encode(amount, forKey: .amount)
        try c.encode(quantity, forKey: .quantity)
        try c.encode(currency, forKey: .currency)
        try c.encode(category, forKey: .category)
        try c.encode(merchant, forKey: .merchant)
        try c.encode(spentOn, forKey: .spentOn)
    }
}

nonisolated struct ExpensePatchDTO: Encodable {
    var item: String?
    var amount: Decimal?
    var quantity: Int?
    var currency: String?
    var category: String?
    var merchant: String?
    var spentOn: String?
    var amountEur: Decimal?

    var isEmpty: Bool {
        item == nil && amount == nil && quantity == nil && currency == nil && category == nil
            && merchant == nil && spentOn == nil && amountEur == nil
    }
}

nonisolated struct ConfirmBodyDTO: Encodable {
    let expenses: [NewExpenseDTO]
}

nonisolated struct ConfirmResultDTO: Decodable {
    var ids: [Int]?
    var id: Int?
    var deleted: Bool?
    var budgetAlerts: [BudgetDTO]?

    var openableIds: [Int] {
        if deleted == true { return [] }
        return ids ?? id.map { [$0] } ?? []
    }
}

nonisolated struct ReceiptDTO: Decodable, Identifiable, Hashable {
    let id: Int
    let merchant: String?
    let total: Decimal?
    let currency: String?
    let spentOn: Date?
    let mimeType: String
    var returnDays: Int?
    var returned: Bool
    let createdAt: Date?
    let expenseCount: Int

    var isPDF: Bool { mimeType == "application/pdf" }
    var day: Date { spentOn ?? createdAt ?? .now }
    var title: String { merchant ?? "Чек" }

    func returnDeadline(calendar: Calendar = .current) -> Date? {
        guard let returnDays, let spentOn else { return nil }
        return calendar.date(byAdding: .day, value: returnDays, to: spentOn)
    }

    func daysLeft(now: Date = .now, calendar: Calendar = .current) -> Int? {
        guard !returned, let deadline = returnDeadline(calendar: calendar) else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: deadline)).day ?? 0
        return days >= 0 ? days : nil
    }
}

nonisolated struct ReceiptPatchDTO: Encodable {
    var returnDays: Int?
    var returned: Bool?
}

nonisolated struct ExpensePage {
    let items: [Expense]
    let totalCount: Int
    let total: Decimal
}

nonisolated struct CategoryDTO: Codable, Hashable, Identifiable {
    let key: String
    var title: String
    var symbol: String
    var color: Int

    var id: String { key }
    var category: ExpenseCategory { ExpenseCategory(rawValue: key) ?? .other }
}

nonisolated struct BudgetDTO: Decodable, Hashable, Identifiable {
    let category: ExpenseCategory
    let limit: Decimal
    let currency: String
    let spent: Decimal
    let left: Decimal
    let percent: Int
    let level: Level

    enum Level: String, Decodable { case ok, warning, over }

    var id: String { category.rawValue }
    var progress: Double { min(Double(percent) / 100, 1) }
}

nonisolated struct InsightDTO: Decodable, Hashable, Identifiable {
    let kind: String
    let severity: Severity
    let category: ExpenseCategory
    let title: String
    let detail: String

    enum Severity: String, Decodable { case alert, warning, info, good }

    var id: String { kind + category.rawValue }
}

nonisolated struct SubscriptionDTO: Decodable, Hashable, Identifiable {
    let id: Int?
    let key: String
    let title: String
    let amount: Decimal
    let currency: String
    let category: ExpenseCategory
    let period: Period
    let lastDate: Date
    let nextDate: Date
    let daysLeft: Int
    let monthlyBase: Decimal

    enum Period: String, Codable {
        case weekly, monthly, yearly

        var title: String {
            switch self {
            case .weekly:  "щотижня"
            case .monthly: "щомісяця"
            case .yearly:  "щороку"
            }
        }
    }

    var listID: String { key }

    func input(status: String) -> SubscriptionInDTO {
        SubscriptionInDTO(key: key, title: title, amount: amount, currency: currency,
                          category: category.rawValue, period: period.rawValue,
                          lastDate: APIDates.day(lastDate), status: status)
    }
}

nonisolated struct SubscriptionsDTO: Decodable {
    let active: [SubscriptionDTO]
    let suggested: [SubscriptionDTO]
    let monthlyTotal: Decimal
    let currency: String
}

nonisolated struct SubscriptionInDTO: Encodable {
    let key: String?
    let title: String
    let amount: Decimal
    let currency: String
    let category: String
    let period: String
    let lastDate: String
    let status: String
}

nonisolated struct BudgetInDTO: Encodable {
    let limit: Decimal
    let currency: String?
}

nonisolated struct NewCategoryDTO: Encodable {
    let title: String
    let symbol: String
    let color: Int
}

nonisolated struct SettingsDTO: Codable {
    var baseCurrency: String
}

nonisolated struct RuleDTO: Decodable, Identifiable, Hashable {
    let id: Int
    let text: String
}

nonisolated struct ImportRowDTO: Decodable, Hashable, Identifiable {
    let index: Int
    let spentOn: Date
    let description: String
    let amount: Decimal
    let currency: String
    let item: String
    let merchant: String?
    let category: ExpenseCategory
    let transfer: Bool
    let duplicateOf: Int?
    let selected: Bool

    var id: Int { index }
}

nonisolated struct ImportDTO: Decodable {
    let importId: String
    let fileName: String
    let rows: [ImportRowDTO]
    let skipped: [String: Int]
}

nonisolated struct LoyaltyCardDTO: Decodable, Hashable, Identifiable {
    let id: Int
    let store: String
    let code: String
    let symbology: String
    let color: String?
    var visits: Int = 0
    var lastVisit: Date?
    var spentThisMonth: Decimal = 0
    var currency: String = "EUR"
}

nonisolated struct NewCardDTO: Encodable {
    let store: String
    let code: String
    let symbology: String
    let color: String?
}

nonisolated struct ProposedIncomeDTO: Codable, Hashable {
    let title: String
    let amount: Decimal
    let currency: String
    let kind: String
    let receivedOn: Date
}

nonisolated struct IncomePreviewDTO: Decodable {
    let incomes: [ProposedIncomeDTO]
}

nonisolated struct IncomeDTO: Decodable, Hashable, Identifiable {
    let id: Int
    let title: String
    let amount: Decimal
    let currency: String
    let kind: String
    let receivedOn: Date
    let amountBase: Decimal?
}

nonisolated struct BalanceDTO: Decodable {
    nonisolated struct Month: Decodable {
        let income: Decimal
        let spent: Decimal
        let saved: Decimal
        let savingsRate: Int?
    }
    let currency: String
    let month: Month
    let since: Date
    let income: Decimal
    let spent: Decimal
    let left: Decimal
    let nextPayday: Date?
    let daysToPayday: Int?
    let perDay: Decimal?
}

enum IncomeKind {
    static let all: [(key: String, title: String, symbol: String)] = [
        ("salary", "Зарплата", "briefcase.fill"), ("freelance", "Фриланс", "laptopcomputer"),
        ("gift", "Подарунок", "gift.fill"), ("refund", "Повернення", "arrow.uturn.backward"),
        ("other", "Інше", "plus.circle.fill")]
    static func title(_ key: String) -> String { all.first { $0.key == key }?.title ?? "Інше" }
    static func symbol(_ key: String) -> String { all.first { $0.key == key }?.symbol ?? "plus.circle.fill" }
}

nonisolated struct GoalDTO: Decodable, Hashable, Identifiable {
    let id: Int
    let title: String
    let target: Decimal
    let currency: String
    let deadline: Date?
    let saved: Decimal
    let left: Decimal
    let percent: Int
    let done: Bool
    let monthsLeft: Int?
    let monthlyNeeded: Decimal?
    let eta: Date?

    var progress: Double { min(1, Double(percent) / 100) }
}

nonisolated struct GoalsDTO: Decodable {
    let goals: [GoalDTO]
    let currency: String
    let usualMonthlySavings: Decimal?
    let monthlyNeededTotal: Decimal
    let verdict: String?
    let shortfall: Decimal?
}

nonisolated struct PricePointDTO: Decodable, Hashable {
    let date: Date
    let price: Decimal

    var value: Double { NSDecimalNumber(decimal: price).doubleValue }
}

nonisolated struct ProductPriceDTO: Decodable, Hashable, Identifiable {
    let product: String
    let currency: String
    let spent: Decimal
    let oldPrice: Decimal
    let newPrice: Decimal
    let changePercent: Int
    let count: Int
    let history: [PricePointDTO]

    var id: String { product + currency }
}

nonisolated struct PricesDTO: Decodable {
    let basketChangePercent: Int?
    let products: [ProductPriceDTO]
    let tracked: Int
}

nonisolated struct MonthlyReviewDTO: Decodable {
    let month: String
    let headline: String
    let summary: String
    let tip: String
    let facts: Facts

    nonisolated struct Facts: Decodable {
        let label: String
        let currency: String
        let spent: Decimal
        let previousSpent: Decimal
        let changePercent: Int?
        let income: Decimal?
        let saved: Decimal?
        let savingsRate: Int?
        let categories: [Category]
        let grew: [Category]
        let fell: [Category]
        let budgetsOver: [BudgetOver]
        let biggest: Biggest
        let noSpendDays: Int
        let purchases: Int
        let subscriptionsMonthly: Decimal
        let goalDeposits: Decimal
    }

    nonisolated struct Category: Decodable, Identifiable {
        let category: String
        let title: String
        let spent: Decimal
        let previous: Decimal
        let changePercent: Int?
        var id: String { category }
    }

    nonisolated struct BudgetOver: Decodable, Identifiable {
        let title: String
        let limit: Decimal
        let spent: Decimal
        let percent: Int
        var id: String { title }
    }

    nonisolated struct Biggest: Decodable {
        let item: String
        let merchant: String?
        let amount: Decimal
        let spentOn: Date
    }
}

nonisolated struct SharedPreviewDTO: Decodable {
    let partnerName: String
    let expenses: [ProposedSharedDTO]
}

nonisolated struct ProposedSharedDTO: Decodable, Hashable {
    let item: String
    let amount: Decimal
    let currency: String
    let category: String
    let spentOn: Date
    let paidByMe: Bool
    let mySharePercent: Int
    let myShare: Decimal
}

nonisolated struct MeDTO: Decodable {
    let role: String
    let partnerName: String?
}

nonisolated struct PartnerDTO: Decodable {
    let name: String
    let active: Bool
    let monthlyLimit: Decimal?
}

nonisolated struct PartnerInviteDTO: Decodable {
    let name: String
    let token: String
}

nonisolated struct SharedExpenseDTO: Decodable, Identifiable {
    let id: Int
    let item: String
    let amount: Decimal
    let currency: String
    let category: String
    let spentOn: Date
    let paidByMe: Bool
    let myShare: Decimal
    let settled: Bool
    let addedByMe: Bool
}

nonisolated struct SharedOverviewDTO: Decodable {
    let me: String
    let partnerName: String?
    let currency: String
    let month: String
    let total: Decimal
    let myPart: Decimal
    let limit: Decimal?
    let left: Decimal?
    let percent: Int?
    let balance: Decimal
    let direction: String
    let expenses: [SharedExpenseDTO]
    let createdId: Int?
}
