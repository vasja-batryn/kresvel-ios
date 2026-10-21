import Foundation
import Observation

struct HomeSummary {
    var monthTotal: Decimal
    var monthName: String
    var previousMonthName: String
    var changePercent: Int?
    var entriesCount: Int
    var missingRateCount: Int
    var byCategory: [CategoryTotal]
    var recent: [Expense]

    private static let monthsLocative = ["січні", "лютому", "березні", "квітні", "травні", "червні",
                                         "липні", "серпні", "вересні", "жовтні", "листопаді", "грудні"]

    static func make(current: [Expense], previous: [Expense], now: Date = .now,
                     calendar: Calendar = .current) -> HomeSummary {
        func sum(_ list: [Expense]) -> Decimal {
            list.compactMap(\.baseAmount).reduce(0, +)
        }
        let total = sum(current)
        let previousTotal = sum(previous)

        var change: Int?
        if previousTotal > 0 {
            let ratio = (total - previousTotal) / previousTotal * 100
            change = NSDecimalNumber(decimal: ratio).intValue
        }

        let grouped = Dictionary(grouping: current.filter { $0.baseAmount != nil }, by: \.category)
        let byCategory = grouped
            .map { category, items in
                CategoryTotal(category: category,
                              total: NSDecimalNumber(decimal: sum(items)).doubleValue)
            }
            .sorted { $0.total > $1.total }

        let month = calendar.component(.month, from: now)
        let year = calendar.component(.year, from: now)
        let yearSuffix = year == calendar.component(.year, from: .now) ? "" : " \(year)"
        return HomeSummary(
            monthTotal: total,
            monthName: monthsLocative[month - 1] + yearSuffix,
            previousMonthName: monthsLocative[(month + 10) % 12],
            changePercent: change,
            entriesCount: current.count,
            missingRateCount: current.filter { $0.baseAmount == nil }.count,
            byCategory: byCategory,
            recent: Array(current.prefix(5))
        )
    }

    static var demo: HomeSummary {
        HomeSummary(monthTotal: Decimal(MockData.monthTotal), monthName: MockData.monthName,
                    previousMonthName: MockData.previousMonthName, changePercent: MockData.changePercent,
                    entriesCount: MockData.entriesCount, missingRateCount: 0,
                    byCategory: MockData.monthByCategory, recent: MockData.recent)
    }
}

@Observable
final class HomeViewModel {
    private(set) var summary: HomeSummary?
    private(set) var budgets: [BudgetDTO] = []
    private(set) var insights: [InsightDTO] = []
    private(set) var activeTrip: TripDTO?
    private(set) var balance: BalanceDTO?
    private(set) var goals: GoalsDTO?
    private(set) var review: MonthlyReviewDTO?
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var isOffline = false
    private(set) var cachedAt: Date?
    var selectedMonth: Date = HomeViewModel.monthStart(of: .now)

    static func monthStart(of date: Date, calendar: Calendar = .current) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? date
    }

    var isCurrentMonth: Bool { selectedMonth == Self.monthStart(of: .now) }

    func select(month: Date) async {
        selectedMonth = Self.monthStart(of: month)
        summary = nil
        await load()
    }

    @ObservationIgnored private let api: APIClient?

    init(api: APIClient?, summary: HomeSummary? = nil) {
        self.api = api
        self.summary = summary
    }

    func load() async {
        guard let api else { return }
        let requested = selectedMonth
        isLoading = true
        defer { isLoading = false }

        let calendar = Calendar.current
        let monthStart = selectedMonth
        guard let nextMonth = calendar.date(byAdding: .month, value: 1, to: monthStart),
              let previousStart = calendar.date(byAdding: .month, value: -1, to: monthStart),
              let previousEnd = calendar.date(byAdding: .day, value: -1, to: monthStart),
              let monthEnd = calendar.date(byAdding: .day, value: -1, to: nextMonth) else { return }
        let now = min(Date.now, monthEnd)

        do {
            async let current = api.expenses(from: monthStart, to: now, limit: 1000)
            async let previous = api.expenses(from: previousStart, to: previousEnd, limit: 1000)
            let currentMonth = try await current
            let previousMonth = try await previous
            guard requested == selectedMonth else { return }
            summary = HomeSummary.make(current: currentMonth, previous: previousMonth, now: now)
            budgets = isCurrentMonth ? (try? await api.budgets()) ?? budgets : []
            insights = isCurrentMonth ? (try? await api.insights()) ?? insights : []
            if let trips = try? await api.trips() { activeTrip = trips.first(where: \.isActive) }
            if isCurrentMonth { await TripActivityController.sync(activeTrip) }
            goals = isCurrentMonth ? (try? await api.goals()) ?? goals : nil
            let isFirstWeek = Calendar.current.component(.day, from: now) <= 7
            if isCurrentMonth && isFirstWeek {
                if review?.month != ReviewMonth.lastFinished { review = (try? await api.latestReview()) ?? nil }
            } else {
                review = nil
            }
            if isCurrentMonth, let fresh = try? await api.balance() {
                balance = fresh.month.income > 0 || fresh.income > 0 ? fresh : nil
            }
            if isCurrentMonth, let summary { WidgetSnapshot.save(summary: summary, budgets: budgets) }
            ExpenseStore.shared.replace(from: monthStart, to: now, with: currentMonth)
            ExpenseStore.shared.replace(from: previousStart, to: previousEnd, with: previousMonth)
            errorMessage = nil
            isOffline = false
            cachedAt = nil
        } catch {
            guard requested == selectedMonth else { return }
            errorMessage = error.localizedDescription
            guard error.isOffline else { return }
            isOffline = true
            let store = ExpenseStore.shared
            let currentMonth = store.expenses(from: monthStart, to: now)
            let previousMonth = store.expenses(from: previousStart, to: previousEnd)
            if summary == nil, store.syncedAt != nil {
                summary = HomeSummary.make(current: currentMonth, previous: previousMonth, now: now)
                cachedAt = store.syncedAt
            }
        }
    }
}
