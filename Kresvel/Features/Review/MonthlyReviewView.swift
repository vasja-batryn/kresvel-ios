import SwiftUI
import UserNotifications

enum ReviewMonth {
    private static let genitive = ["січня", "лютого", "березня", "квітня", "травня", "червня",
                                   "липня", "серпня", "вересня", "жовтня", "листопада", "грудня"]

    static func key(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", parts.year ?? 2000, parts.month ?? 1)
    }

    static var lastFinished: String {
        key(Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now)
    }

    static func shift(_ month: String, by value: Int) -> String {
        let parts = month.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return month }
        let index = parts[0] * 12 + parts[1] - 1 + value
        return String(format: "%04d-%02d", index / 12, index % 12 + 1)
    }

    static func genitiveName(_ month: String) -> String {
        guard let number = Int(month.suffix(2)), (1...12).contains(number) else { return month }
        return genitive[number - 1]
    }
}

enum MonthlyReviewReminder {
    private static let id = "monthly-review"

    static func enable() async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }

        let content = UNMutableNotificationContent()
        content.title = "Огляд місяця готовий"
        content.body = "Скільки витратив, що змінилось і одна порада на новий місяць."
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(day: 1, hour: 10), repeats: true)
        do {
            try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            return true
        } catch {
            return false
        }
    }

    static func disable() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }
}

struct MonthlyReviewCard: View {
    let review: MonthlyReviewDTO
    var onOpen: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Огляд \(ReviewMonth.genitiveName(review.month))", systemImage: "sparkles")
                    .font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.ink)
                Spacer()
                Button("Читати", action: onOpen).font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.accentText)
            }
            Text(review.headline)
                .font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.ink)
            if let change = review.facts.changePercent {
                Text("\(Money.format(review.facts.spent, review.facts.currency)) · \(change > 0 ? "+" : "")\(change)% до попереднього")
                    .font(.system(size: 13)).monospacedDigit().foregroundStyle(Theme.ink2)
            }
        }
        .padding(16)
        .card()
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
    }
}

struct MonthlyReviewView: View {
    @State private var month: String
    @State private var review: MonthlyReviewDTO?
    @State private var isLoading = false
    @State private var errorMessage: String?
    private let api = APIClient()

    init(month: String = ReviewMonth.lastFinished, review: MonthlyReviewDTO? = nil) {
        _month = State(initialValue: review?.month ?? month)
        _review = State(initialValue: review)
    }

    var body: some View {
        List {
            Section { monthSwitcher }
                .listRowBackground(Color.clear)
            if let review, review.month == month {
                content(review)
            } else if isLoading {
                Section {
                    VStack(spacing: 8) {
                        ProgressView()
                        Text("Агент читає твій місяць…").font(.system(size: 13)).foregroundStyle(Theme.ink2)
                    }
                    .frame(maxWidth: .infinity, minHeight: 120)
                }
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(Theme.ink2) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Огляд місяця")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            Menu {
                Button("Переписати огляд", systemImage: "arrow.clockwise") { Task { await load(refresh: true) } }
            } label: { Image(systemName: "ellipsis.circle") }
            .disabled(review == nil || isLoading)
        }
        .task(id: month) { if review?.month != month { await load() } }
    }

    private var monthSwitcher: some View {
        HStack {
            Button { month = ReviewMonth.shift(month, by: -1) } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("Попередній місяць")
            Spacer()
            Text(review?.month == month ? review!.facts.label.capitalized : month)
                .font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.ink)
            Spacer()
            Button { month = ReviewMonth.shift(month, by: 1) } label: { Image(systemName: "chevron.right") }
                .disabled(month >= ReviewMonth.lastFinished)
                .accessibilityLabel("Наступний місяць")
        }
        .buttonStyle(.borderless)
        .foregroundStyle(Theme.accentText)
    }

    @ViewBuilder
    private func content(_ review: MonthlyReviewDTO) -> some View {
        let f = review.facts
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text(review.headline).font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.ink)
                Text(review.summary).font(.system(size: 15)).foregroundStyle(Theme.ink)
            }
            .padding(.vertical, 4)
            Label { Text(review.tip).font(.system(size: 15)) } icon: { Image(systemName: "lightbulb.fill").foregroundStyle(Theme.warn) }
                .listRowBackground(Theme.warnSoft)
        }
        Section("Цифри") {
            number("Витрачено", Money.format(f.spent, f.currency),
                   f.changePercent.map { "\($0 > 0 ? "+" : "")\($0)% до попереднього місяця" })
            if let saved = f.saved, let rate = f.savingsRate {
                number("Відкладено", Money.format(saved, f.currency), "\(rate)% доходу \(Money.format(f.income ?? 0, f.currency))")
            }
            number("Найбільша покупка", Money.format(f.biggest.amount, f.currency),
                   [f.biggest.item, f.biggest.merchant].compactMap { $0 }.joined(separator: " · "))
            number("Днів без витрат", "\(f.noSpendDays)", "\(f.purchases) \(Plural.records(f.purchases)) за місяць")
            if f.subscriptionsMonthly > 0 {
                number("Підписки", Money.format(f.subscriptionsMonthly, f.currency), "на місяць")
            }
            if f.goalDeposits > 0 {
                number("На цілі", Money.format(f.goalDeposits, f.currency), nil)
            }
        }
        if !f.budgetsOver.isEmpty {
            Section("Перевищені бюджети") {
                ForEach(f.budgetsOver) { b in
                    number(b.title, "\(b.percent)%", "\(Money.format(b.spent, f.currency)) з \(Money.format(b.limit, f.currency))")
                }
            }
        }
        Section("Категорії") {
            ForEach(f.categories.filter { $0.spent > 0 }) { c in
                HStack {
                    Text(c.title).foregroundStyle(Theme.ink)
                    Spacer()
                    if let change = c.changePercent, change != 0 {
                        Text("\(change > 0 ? "+" : "")\(change)%")
                            .font(.system(size: 12, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(change > 0 ? Theme.redText : Theme.green)
                    }
                    Text(Money.format(c.spent, f.currency)).monospacedDigit().foregroundStyle(Theme.ink)
                }
                .font(.system(size: 15))
            }
        }
    }

    private func number(_ title: String, _ value: String, _ note: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15)).foregroundStyle(Theme.ink)
                if let note, !note.isEmpty { Text(note).font(.system(size: 12)).foregroundStyle(Theme.ink2) }
            }
            Spacer()
            Text(value).font(.system(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.ink)
        }
    }

    private func load(refresh: Bool = false) async {
        let requested = month
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let fresh = try await api.review(month: requested, refresh: refresh)
            guard requested == month else { return }
            review = fresh
            errorMessage = nil
        } catch APIError.notFound {
            guard requested == month else { return }
            errorMessage = "За цей місяць немає витрат — огляду не буде."
        } catch {
            guard requested == month else { return }
            errorMessage = error.localizedDescription
        }
    }
}
