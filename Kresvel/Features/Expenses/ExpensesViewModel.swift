import Foundation
import Observation

enum ExpensePeriod: String, CaseIterable, Identifiable {
    case week, month, year
    var id: String { rawValue }

    var title: String {
        switch self {
        case .week:  "Тиждень"
        case .month: "Місяць"
        case .year:  "Рік"
        }
    }

    func chipTitle(now: Date = .now, calendar: Calendar = .current) -> String {
        switch self {
        case .week:
            return "Цей тиждень"
        case .month:
            let months = ["Січень", "Лютий", "Березень", "Квітень", "Травень", "Червень",
                          "Липень", "Серпень", "Вересень", "Жовтень", "Листопад", "Грудень"]
            return months[calendar.component(.month, from: now) - 1]
        case .year:
            return String(calendar.component(.year, from: now))
        }
    }

    func interval(now: Date = .now, calendar: Calendar = .current) -> DateInterval {
        let component: Calendar.Component = switch self {
        case .week:  .weekOfYear
        case .month: .month
        case .year:  .year
        }
        return calendar.dateInterval(of: component, for: now) ?? DateInterval(start: now, duration: 0)
    }
}

struct DaySection: Identifiable {
    let day: Date
    let expenses: [Expense]
    var id: Date { day }

    var total: Decimal { expenses.compactMap(\.baseAmount).reduce(0, +) }
}

struct ExpenseQuery: Equatable {
    var period: ExpensePeriod
    var categories: Set<ExpenseCategory>
    var currency: String?
    var search: String
}

@Observable
final class ExpensesViewModel {
    private(set) var expenses: [Expense] = []
    private(set) var isLoading = false
    private(set) var isLoadingMore = false
    private(set) var isOfflineData = false
    private(set) var totalCount = 0
    private var serverTotal: Decimal = 0
    var errorMessage: String?

    var period: ExpensePeriod = .month
    var categories: Set<ExpenseCategory> = []
    var currency: String?
    var search = ""

    static let pageSize = 50

    @ObservationIgnored private let api: APIClient?

    init(api: APIClient?, expenses: [Expense] = []) {
        self.api = api
        self.expenses = expenses
        self.totalCount = expenses.count
    }

    var query: ExpenseQuery { ExpenseQuery(period: period, categories: categories, currency: currency, search: search) }
    var hasFilters: Bool { !categories.isEmpty || currency != nil || !search.isEmpty }
    var hasMore: Bool { !isOfflineData && expenses.count < totalCount }

    var filtered: [Expense] {
        expenses.filter { expense in
            (categories.isEmpty || categories.contains(expense.category))
            && (currency == nil || expense.currency == currency)
            && matchesSearch(expense)
        }
    }

    var sections: [DaySection] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filtered) { calendar.startOfDay(for: $0.spentOn) }
        return grouped
            .map { DaySection(day: $0.key, expenses: $0.value) }
            .sorted { $0.day > $1.day }
    }

    var resultCount: Int { api == nil || isOfflineData ? filtered.count : totalCount }
    var filteredTotal: Decimal {
        api == nil || isOfflineData ? filtered.compactMap(\.baseAmount).reduce(0, +) : serverTotal
    }

    private func matchesSearch(_ expense: Expense) -> Bool {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return true }
        let amount = Money.format(expense.amount, expense.currency).lowercased()
        return expense.item.lowercased().contains(query)
            || (expense.merchant?.lowercased().contains(query) ?? false)
            || amount.contains(query.replacingOccurrences(of: ".", with: ","))
    }

    func resetFilters() {
        categories = []
        currency = nil
        search = ""
    }

    func load() async {
        guard let api else { return }
        let requested = query
        let interval = period.interval()
        isLoading = true
        defer { isLoading = false }
        do {
            let page = try await api.expensePage(from: interval.start, to: interval.end, categories: categories,
                                                 currency: currency, search: search, offset: 0, limit: Self.pageSize)
            guard requested == query else { return }
            apply(page, replacing: true)
            isOfflineData = false
            errorMessage = nil
            if !hasFilters && !hasMore {
                ExpenseStore.shared.replace(from: interval.start, to: interval.end, with: page.items)
            }
        } catch {
            guard requested == query, !(error is CancellationError) else { return }
            errorMessage = error.localizedDescription
            if error.isOffline, let syncedAt = ExpenseStore.shared.syncedAt {
                expenses = ExpenseStore.shared.expenses(from: interval.start, to: interval.end)
                isOfflineData = true
                errorMessage = "Немає зв'язку з сервером. Показуємо збережене \(OfflineText.time(syncedAt))."
            }
        }
    }

    func loadMore() async {
        guard let api, hasMore, !isLoading, !isLoadingMore else { return }
        let requested = query
        let interval = period.interval()
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let page = try await api.expensePage(from: interval.start, to: interval.end, categories: categories,
                                                 currency: currency, search: search,
                                                 offset: expenses.count, limit: Self.pageSize)
            guard requested == query else { return }
            apply(page, replacing: false)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func apply(_ page: ExpensePage, replacing: Bool) {
        if replacing {
            expenses = page.items
        } else {
            let known = Set(expenses.map(\.id))
            expenses += page.items.filter { !known.contains($0.id) }
        }
        totalCount = page.totalCount
        serverTotal = page.total
        ExpenseStore.shared.upsert(page.items)
    }

    func delete(_ expense: Expense) async {
        guard let api else {
            expenses.removeAll { $0.id == expense.id }
            return
        }
        do {
            try await api.deleteExpense(id: expense.id)
            expenses.removeAll { $0.id == expense.id }
            totalCount = max(0, totalCount - 1)
            serverTotal -= expense.baseAmount ?? 0
            ExpenseStore.shared.delete(id: expense.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

enum DayHeader {
    private static let weekdays = ["нд", "пн", "вт", "ср", "чт", "пт", "сб"]
    private static let months = ["січ", "лют", "бер", "кві", "тра", "чер",
                                 "лип", "сер", "вер", "жов", "лис", "гру"]

    static func title(_ day: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.weekday, .day, .month], from: day)
        let base = "\(weekdays[(c.weekday ?? 1) - 1]) \(c.day ?? 0) \(months[(c.month ?? 1) - 1])"
        if calendar.isDateInToday(day) { return "Сьогодні, \(base)" }
        if calendar.isDateInYesterday(day) { return "Вчора, \(base)" }
        return base.prefix(1).uppercased() + base.dropFirst()
    }
}
