import Foundation
import SwiftData

@Model
final class CachedExpense {
    @Attribute(.unique) var id: Int
    var item: String
    var amount: Decimal
    var quantity: Int
    var currency: String
    var category: String
    var merchant: String?
    var spentOn: Date
    var rawText: String?
    var amountEur: Decimal?
    var fxRate: Decimal?
    var amountBase: Decimal?
    var createdAt: Date?
    var receiptId: Int?

    init(_ expense: Expense) {
        id = expense.id
        item = expense.item
        amount = expense.amount
        quantity = expense.quantity
        currency = expense.currency
        category = expense.category.rawValue
        merchant = expense.merchant
        spentOn = expense.spentOn
        rawText = expense.rawText
        amountEur = expense.amountEur
        fxRate = expense.fxRate
        amountBase = expense.amountBase
        createdAt = expense.createdAt
        receiptId = expense.receiptId
    }

    func update(from expense: Expense) {
        item = expense.item
        amount = expense.amount
        quantity = expense.quantity
        currency = expense.currency
        category = expense.category.rawValue
        merchant = expense.merchant
        spentOn = expense.spentOn
        rawText = expense.rawText
        amountEur = expense.amountEur
        fxRate = expense.fxRate
        amountBase = expense.amountBase
        createdAt = expense.createdAt
        receiptId = expense.receiptId
    }

    var expense: Expense {
        Expense(id: id, item: item, amount: amount, quantity: quantity, currency: currency,
                category: ExpenseCategory(rawValue: category) ?? .other, merchant: merchant, spentOn: spentOn,
                rawText: rawText, amountEur: amountEur, fxRate: fxRate, amountBase: amountBase,
                createdAt: createdAt, receiptId: receiptId)
    }
}

final class ExpenseStore {
    static let shared = ExpenseStore()

    private let context: ModelContext?
    private static let syncedAtKey = "expensesSyncedAt"

    private init() {
        let container = try? ModelContainer(for: CachedExpense.self)
        context = container.map { ModelContext($0) }
    }

    var syncedAt: Date? { UserDefaults.standard.object(forKey: Self.syncedAtKey) as? Date }

    func replace(from: Date, to: Date, with expenses: [Expense]) {
        guard let context else { return }
        let fresh = Dictionary(expenses.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        for cached in fetch(from: from, to: to) where fresh[cached.id] == nil {
            context.delete(cached)
        }
        insertOrUpdate(expenses, in: context)
        try? context.save()
        UserDefaults.standard.set(Date.now, forKey: Self.syncedAtKey)
    }

    func upsert(_ expenses: [Expense]) {
        guard let context, !expenses.isEmpty else { return }
        insertOrUpdate(expenses, in: context)
        try? context.save()
    }

    private func insertOrUpdate(_ expenses: [Expense], in context: ModelContext) {
        for expense in expenses {
            if let cached = find(id: expense.id) {
                cached.update(from: expense)
            } else {
                context.insert(CachedExpense(expense))
            }
        }
    }

    func expenses(from: Date, to: Date) -> [Expense] {
        fetch(from: from, to: to).map(\.expense)
    }

    func expense(id: Int) -> Expense? {
        find(id: id)?.expense
    }

    func delete(id: Int) {
        guard let context, let cached = find(id: id) else { return }
        context.delete(cached)
        try? context.save()
    }

    private func fetch(from: Date, to: Date) -> [CachedExpense] {
        guard let context else { return [] }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: from)
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: to)) ?? to
        let descriptor = FetchDescriptor<CachedExpense>(
            predicate: #Predicate { $0.spentOn >= start && $0.spentOn < end },
            sortBy: [SortDescriptor(\.spentOn, order: .reverse), SortDescriptor(\.id, order: .reverse)])
        return (try? context.fetch(descriptor)) ?? []
    }

    private func find(id: Int) -> CachedExpense? {
        guard let context else { return nil }
        var descriptor = FetchDescriptor<CachedExpense>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }
}

extension Error {
    var isOffline: Bool {
        if case APIError.offline = self as? APIError ?? .badResponse { return true }
        return false
    }
}

enum OfflineText {
    static func time(_ date: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDateInToday(date) ? "о \(time)" : "\(DayText.short(date)) о \(time)"
    }
}
