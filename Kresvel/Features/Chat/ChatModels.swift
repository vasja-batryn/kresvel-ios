import Foundation

struct ChatMessage: Identifiable {
    let id = UUID()
    var kind: Kind

    enum Kind {
        case timestamp(String)
        case user(String, failed: Bool = false)
        case agent(String)
        case report(ReportAnswer)
        case choices([String], selected: String?)
        case action(PendingAction)
        case afford(AffordDTO)
        case card(LoyaltyCardDTO)
    }
}

struct PendingAction: Identifiable {
    static let ttl: TimeInterval = 600

    let id: String
    var kind: Kind
    var createdAt: Date
    var status: Status = .pending
    var resultIds: [Int] = []
    var budgetAlerts: [BudgetDTO] = []
    var debts: [DebtPreviewDTO] = []

    enum Kind {
        case save([Expense])
        case update(UpdatePreview)
        case delete(Expense)
        case income([ProposedIncomeDTO])
        case shared(partner: String, items: [ProposedSharedDTO])
    }

    enum Status {
        case pending, confirmed, cancelled
    }

    func remaining(at date: Date) -> TimeInterval {
        max(0, Self.ttl - date.timeIntervalSince(createdAt))
    }
}

struct UpdatePreview {
    var title: String
    var expense: Expense?
    var changes: [FieldChange]
    var note: String?
    var resultText: String
    var keptText: String
}

struct FieldChange: Identifiable {
    let id = UUID()
    var label: String
    var old: String
    var new: String
}

struct ReportAnswer {
    var markdown: String
    var bars: [(label: String, value: Double)]
    var highlightedBar: Int?
    var stores: [(name: String, count: String, total: Double)]
    var currency: String = BaseCurrency.code
    var category: ExpenseCategory? = nil
}
