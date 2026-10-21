import SwiftUI

struct PlanView: View {
    let home: HomeViewModel
    var onChanged: () -> Void = {}

    @State private var subscriptions: SubscriptionsDTO?
    @State private var shared: SharedOverviewDTO?
    @State private var debtPeople = 0

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                section("Цей місяць") {
                    tile("Бюджети", "chart.pie.fill", 0x16884C, budgetsText) { BudgetsView(onChanged: onChanged) }
                    tile("Доходи", "arrow.down.circle.fill", 0x2F9E44, incomeText) { IncomesView(onChanged: onChanged) }
                    tile("Підписки", "repeat", 0x7048E8, subscriptionsText) { SubscriptionsView() }
                    tile("Спільний бюджет", "person.2.fill", 0x1098AD, sharedText) { PartnerSettingsView() }
                }
                section("Наперед") {
                    tile("Цілі", "target", 0xF08C00, goalsText) { GoalsView() }
                    tile("Подорожі", "airplane", 0x1C7ED6, tripText) { TripsView() }
                    tile("Борги", "arrow.left.arrow.right", 0x0C8599, debtsText) { DebtsView() }
                    tile("Огляди місяців", "sparkles", 0x7048E8, "підсумки від агента") { MonthlyReviewView() }
                }
                section("Під рукою") {
                    tile("Ціни продуктів", "chart.line.uptrend.xyaxis", 0xE03131, "що подорожчало") { PricesView() }
                    tile("Картки", "barcode", 0xC2255C, "штрихкоди на касі") { CardsView() }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .background(Theme.bg)
        .safeAreaInset(edge: .top, spacing: 0) {
            Text("Планування")
                .font(.system(size: 34, weight: .bold))
                .tracking(-1)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .background(Theme.bg)
        }
        .task { await load() }
        .refreshable {
            await home.load()
            await load()
        }
    }

    private func load() async {
        let api = APIClient()
        subscriptions = try? await api.subscriptions()
        debtPeople = (try? await api.debts())?.people.count ?? 0
        var hasShared = SharedConnection.isRemote
        if !hasShared { hasShared = (try? await api.partner()) != nil }
        if hasShared {
            shared = try? await SharedConnection.client().shared()
        }
    }

    private var budgetsText: String {
        guard !home.budgets.isEmpty else { return "ліміти на категорії" }
        let over = home.budgets.filter { $0.level == .over }.count
        return over == 0 ? "усе в межах" : "перевищено: \(over)"
    }

    private var incomeText: String {
        guard let balance = home.balance else { return "зарплата й інше" }
        return "лишилось \(Money.format(balance.left, balance.currency))"
    }

    private var subscriptionsText: String {
        guard let subscriptions, !subscriptions.active.isEmpty else { return "регулярні списання" }
        return "\(Money.format(subscriptions.monthlyTotal, subscriptions.currency)) / міс"
    }

    private var sharedText: String {
        guard let shared else { return "разом з партнером" }
        let name = shared.partnerName ?? "партнер"
        switch shared.direction {
        case "they_owe_me": return "\(name) повертає \(Money.format(shared.balance, shared.currency))"
        case "i_owe":       return "ти повертаєш \(Money.format(-shared.balance, shared.currency))"
        default:            return "у розрахунку"
        }
    }

    private var goalsText: String {
        let active = home.goals?.goals.filter { !$0.done } ?? []
        guard !active.isEmpty else { return "на що збираєш" }
        let percent = active.map(\.percent).reduce(0, +) / active.count
        return "\(active.count) · в середньому \(percent)%"
    }

    private var tripText: String {
        guard let trip = home.activeTrip else { return "бюджет поїздки" }
        if let day = trip.dayNumber { return "\(trip.title) · день \(day) з \(trip.days)" }
        return trip.title
    }

    private var debtsText: String {
        debtPeople == 0 ? "хто кому винен" : "людей: \(debtPeople)"
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .tracking(-0.4)
                .foregroundStyle(Theme.ink)
            LazyVGrid(columns: columns, spacing: 12, content: content)
        }
    }

    private func tile<Destination: View>(_ title: String, _ symbol: String, _ color: UInt32, _ subtitle: String,
                                         @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            PlanTile(title: title, symbol: symbol, color: Color(hex: color), subtitle: subtitle)
        }
        .buttonStyle(.plain)
    }
}

struct PlanTile: View {
    let title: String
    let symbol: String
    let color: Color
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(color, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            Spacer(minLength: 0)
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundStyle(Theme.ink2)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
        .padding(14)
        .card(radius: 20)
        .contentShape(Rectangle())
    }
}
