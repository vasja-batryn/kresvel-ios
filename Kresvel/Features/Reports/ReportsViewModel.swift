import Foundation
import Observation

enum ReportPeriod: String, CaseIterable, Identifiable {
    case week, month, year

    var id: Self { self }

    var title: String {
        switch self {
        case .week:  "Тиждень"
        case .month: "Місяць"
        case .year:  "Рік"
        }
    }

    var component: Calendar.Component {
        switch self {
        case .week:  .weekOfYear
        case .month: .month
        case .year:  .year
        }
    }

    var bucket: Calendar.Component { self == .year ? .month : .day }
}

struct ReportBar: Identifiable, Hashable {
    let date: Date
    let total: Double
    var id: Date { date }
}

struct MerchantTotal: Identifiable, Hashable {
    let name: String
    let total: Double
    var id: String { name }
}

@Observable
final class ReportsViewModel {
    var period: ReportPeriod = .month
    private(set) var offset = 0
    var selectedDay: Date?

    private(set) var expenses: [Expense] = []
    private(set) var previous: [Expense] = []
    private(set) var isLoading = false
    var errorMessage: String?

    @ObservationIgnored private let api: APIClient?
    @ObservationIgnored let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "uk_UA")
        c.firstWeekday = 2
        return c
    }()

    init(api: APIClient?, expenses: [Expense] = [], previous: [Expense] = []) {
        self.api = api
        self.expenses = expenses
        self.previous = previous
    }

    var canGoForward: Bool { offset < 0 }

    func move(by step: Int) async {
        offset = min(0, offset + step)
        selectedDay = nil
        await load()
    }

    func periodChanged() async {
        offset = 0
        selectedDay = nil
        await load()
    }

    func load() async {
        guard let api else { return }
        let requested = (period, offset)
        let current = interval(offset: offset)
        let before = interval(offset: offset - 1)
        isLoading = true
        defer { isLoading = false }
        do {
            async let c = api.expenses(from: current.start, to: lastDay(of: current), limit: 5000)
            async let p = api.expenses(from: before.start, to: lastDay(of: before), limit: 5000)
            let (loaded, loadedPrevious) = try await (c, p)
            guard requested == (period, offset) else { return }
            expenses = loaded
            previous = loadedPrevious
            ExpenseStore.shared.replace(from: current.start, to: lastDay(of: current), with: loaded)
            ExpenseStore.shared.replace(from: before.start, to: lastDay(of: before), with: loadedPrevious)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            if error.isOffline, let syncedAt = ExpenseStore.shared.syncedAt {
                expenses = ExpenseStore.shared.expenses(from: current.start, to: lastDay(of: current))
                previous = ExpenseStore.shared.expenses(from: before.start, to: lastDay(of: before))
                errorMessage = "Немає зв'язку з сервером. Звіт зі збереженого \(OfflineText.time(syncedAt))."
            }
        }
    }

    func interval(offset: Int) -> DateInterval {
        let base = calendar.date(byAdding: period.component, value: offset, to: .now) ?? .now
        return calendar.dateInterval(of: period.component, for: base) ?? DateInterval(start: base, duration: 0)
    }

    var currentInterval: DateInterval { interval(offset: offset) }

    func lastDay(of interval: DateInterval) -> Date {
        calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.end
    }

    var title: String {
        let i = currentInterval
        switch period {
        case .month:
            return ReportDates.monthYear(i.start)
        case .year:
            return String(calendar.component(.year, from: i.start))
        case .week:
            let last = lastDay(of: i)
            if calendar.isDate(i.start, equalTo: last, toGranularity: .month) {
                return "\(calendar.component(.day, from: i.start))–\(ReportDates.dayMonth(last))"
            }
            return "\(ReportDates.dayMonth(i.start)) – \(ReportDates.dayMonth(last))"
        }
    }

    var compareLabel: String {
        let before = interval(offset: offset - 1).start
        switch period {
        case .week:  return "до минулого тижня"
        case .month: return "до \(ReportDates.shortMonth(before))"
        case .year:  return "до \(calendar.component(.year, from: before))"
        }
    }

    private func baseValue(_ e: Expense) -> Double? {
        e.baseAmount.map { NSDecimalNumber(decimal: $0).doubleValue }
    }

    var total: Double { expenses.compactMap(baseValue).reduce(0, +) }
    var previousTotal: Double { previous.compactMap(baseValue).reduce(0, +) }
    var missingRateCount: Int { expenses.filter { $0.baseAmount == nil }.count }
    var isEmpty: Bool { expenses.isEmpty }

    var changePercent: Int? {
        guard previousTotal > 0 else { return nil }
        return Int(((total - previousTotal) / previousTotal * 100).rounded())
    }

    var byCategory: [CategoryTotal] {
        Dictionary(grouping: expenses, by: \.category)
            .map { CategoryTotal(category: $0.key, total: $0.value.compactMap(baseValue).reduce(0, +)) }
            .filter { $0.total > 0 }
            .sorted { $0.total > $1.total }
    }

    var bars: [ReportBar] {
        let i = currentInterval
        var sums: [Date: Double] = [:]
        for e in expenses {
            guard let value = baseValue(e), let key = calendar.dateInterval(of: period.bucket, for: e.spentOn)?.start else { continue }
            sums[key, default: 0] += value
        }
        var result: [ReportBar] = []
        var cursor = i.start
        while cursor < i.end {
            result.append(ReportBar(date: cursor, total: sums[cursor] ?? 0))
            guard let next = calendar.date(byAdding: period.bucket, value: 1, to: cursor) else { break }
            cursor = next
        }
        return result
    }

    private var elapsedBuckets: Int {
        let i = currentInterval
        let end = min(i.end, calendar.date(byAdding: period.bucket, value: 1, to: .now) ?? i.end)
        let count = bars.filter { $0.date < end }.count
        return max(count, 1)
    }

    var average: Double { total / Double(elapsedBuckets) }

    func isHighlighted(_ bar: ReportBar) -> Bool {
        if period == .week { return bar.date == selectedBar?.date }
        return calendar.isDate(bar.date, equalTo: .now, toGranularity: period.bucket)
    }

    var selectedBar: ReportBar? {
        if let selectedDay, let bar = bars.first(where: { calendar.isDate($0.date, inSameDayAs: selectedDay) }) {
            return bar
        }
        return bars.max { $0.total < $1.total }
    }

    func expenses(on day: Date) -> [Expense] {
        expenses.filter { calendar.isDate($0.spentOn, inSameDayAs: day) }
    }

    var topMerchants: [MerchantTotal] {
        Dictionary(grouping: expenses.filter { $0.merchant != nil }, by: { $0.merchant! })
            .map { MerchantTotal(name: $0.key, total: $0.value.compactMap(baseValue).reduce(0, +)) }
            .filter { $0.total > 0 }
            .sorted { $0.total > $1.total }
            .prefix(5)
            .map { $0 }
    }

    var mostExpensiveMonth: ReportBar? {
        bars.filter { $0.total > 0 }.max { $0.total < $1.total }
    }

    var topCategory: (category: ExpenseCategory, share: Double)? {
        guard let first = byCategory.first, total > 0 else { return nil }
        return (first.category, first.total / total)
    }
}

enum ReportDates {
    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "uk_UA")
        f.dateFormat = format
        return f
    }

    private static let monthYearFormatter = formatter("LLLL yyyy")
    private static let monthFormatter = formatter("LLLL")
    private static let dayMonthFormatter = formatter("d MMMM")
    private static let weekdayFormatter = formatter("EEEEEE d")

    static func monthYear(_ date: Date) -> String { monthYearFormatter.string(from: date).capitalizedFirst }
    static func month(_ date: Date) -> String { monthFormatter.string(from: date).capitalizedFirst }
    static func dayMonth(_ date: Date) -> String { dayMonthFormatter.string(from: date) }
    static func weekdayDay(_ date: Date) -> String { weekdayFormatter.string(from: date).capitalizedFirst }
    static func shortMonth(_ date: Date) -> String { String(monthFormatter.string(from: date).prefix(3)) }

    static let monthLetters = ["С", "Л", "Б", "К", "Т", "Ч", "Л", "С", "В", "Ж", "Л", "Г"]
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
