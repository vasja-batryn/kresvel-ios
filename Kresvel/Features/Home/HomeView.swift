import SwiftUI

struct HomeView: View {
    let model: HomeViewModel
    var onWrite: () -> Void = {}
    var onScanReceipt: () -> Void = {}
    var onOpenReports: () -> Void = {}
    var onOpenAll: () -> Void = {}
    var onOpenExpense: (Expense) -> Void = { _ in }
    var onAsk: (String) -> Void = { _ in }
    var onOpenSettings: () -> Void = {}
    var onRepeat: (Expense) -> Void = { _ in }

    @State private var isMonthPickerOpen = false
    @State private var isBudgetsOpen = false
    @State private var isIncomesOpen = false
    @State private var isGoalsOpen = false
    @State private var isReviewOpen = false
    @State private var openedTrip: TripDTO?

    private let queue = OfflineQueue.shared
    @AppStorage(SettingsKey.userName) private var userName = ""
    @AppStorage(SettingsKey.hideAmounts) private var hideAmounts = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if model.isOffline {
                    ServerOfflineBanner(cachedAt: model.cachedAt) { Task { await model.load() } }
                } else if let error = model.errorMessage {
                    OfflineBanner(message: error) { Task { await model.load() } }
                }
                if !queue.items.isEmpty {
                    PendingQueueBanner(queue: queue)
                }
                if let trip = model.activeTrip {
                    TripBanner(trip: trip) { openedTrip = trip }
                }
                if let summary = model.summary {
                    monthTotal(summary)
                        .contentShape(Rectangle())
                        .simultaneousGesture(monthSwipe)
                    if summary.entriesCount == 0 {
                        EmptyHomeCard(onExample: onAsk)
                        quickActions
                    } else {
                        if let review = model.review {
                            MonthlyReviewCard(review: review) { isReviewOpen = true }
                        }
                        if let balance = model.balance, model.isCurrentMonth {
                            BalanceCard(balance: balance) { isIncomesOpen = true }
                        }
                        if let goals = model.goals, !goals.goals.isEmpty {
                            GoalsCard(overview: goals) { isGoalsOpen = true }
                        }
                        if !model.insights.isEmpty {
                            InsightsCard(insights: model.insights) {
                                onAsk("Що цікавого в моїх витратах цього місяця?")
                            }
                        }
                        if !model.budgets.isEmpty {
                            BudgetsCard(budgets: model.budgets) { isBudgetsOpen = true }
                        }
                        if !summary.byCategory.isEmpty {
                            CategoriesCard(items: summary.byCategory, onOpenReports: onOpenReports)
                        }
                        quickActions
                        RecentSection(expenses: summary.recent, onOpenAll: onOpenAll, onOpen: onOpenExpense,
                                      onRepeat: onRepeat, onAsk: onAsk)
                    }
                } else if model.isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                } else {
                    quickActions
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .background(Theme.bg)
        .task { await model.load() }
        .refreshable { await model.load() }
        .sensoryFeedback(.selection, trigger: model.selectedMonth)
        .sheet(isPresented: $isMonthPickerOpen) {
            MonthPickerSheet(selected: model.selectedMonth) { month in
                Task { await model.select(month: month) }
            }
            .presentationDetents([.height(420)])
        }
        .sheet(item: $openedTrip, onDismiss: { Task { await model.load() } }) { trip in
            NavigationStack {
                TripDetailView(trip: trip)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Готово") { openedTrip = nil } }
                    }
            }
        }
        .sheet(isPresented: $isReviewOpen) {
            NavigationStack {
                MonthlyReviewView(review: model.review)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Готово") { isReviewOpen = false } }
                    }
            }
        }
        .sheet(isPresented: $isGoalsOpen, onDismiss: { Task { await model.load() } }) {
            NavigationStack {
                GoalsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Готово") { isGoalsOpen = false } }
                    }
            }
        }
        .sheet(isPresented: $isIncomesOpen, onDismiss: { Task { await model.load() } }) {
            NavigationStack {
                IncomesView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Готово") { isIncomesOpen = false } }
                    }
            }
        }
        .sheet(isPresented: $isBudgetsOpen, onDismiss: { Task { await model.load() } }) {
            NavigationStack {
                BudgetsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Готово") { isBudgetsOpen = false } }
                    }
            }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 0) {
                Text(greeting)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.ink2)
                Text(userName.isEmpty ? "друже" : userName)
                    .font(.system(size: 22, weight: .bold))
                    .tracking(-0.4)
                    .foregroundStyle(Theme.ink)
            }
            Spacer()
            HStack(spacing: 8) {
                Button { hideAmounts.toggle() } label: {
                    Image(systemName: hideAmounts ? "eye.slash" : "eye")
                        .font(.system(size: 17))
                        .foregroundStyle(hideAmounts ? Theme.accentText : Theme.ink)
                        .frame(width: 44, height: 44)
                        .card(radius: 22)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(hideAmounts ? "Показати суми" : "Приховати суми")
                Button { isMonthPickerOpen = true } label: {
                    Image(systemName: model.isCurrentMonth ? "calendar" : "calendar.badge.clock")
                        .font(.system(size: 19))
                        .foregroundStyle(model.isCurrentMonth ? Theme.ink : Theme.accentText)
                        .frame(width: 44, height: 44)
                        .card(radius: 22)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Обрати місяць")
                Button(action: onOpenSettings) {
                    Text(userName.isEmpty ? "🙂" : String(userName.prefix(1)).uppercased())
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(
                            LinearGradient(colors: [Color(hex: 0x7FA1FF), Color(hex: 0x2F5BFF)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Налаштування")
            }
        }
        .frame(height: 44)
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12:  "Доброго ранку,"
        case 12..<18: "Добрий день,"
        default:      "Добрий вечір,"
        }
    }

    private var monthSwipe: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                let dx = value.translation.width
                guard abs(dx) > abs(value.translation.height) * 2 else { return }
                let step = dx < 0 ? 1 : -1
                if step > 0 && model.isCurrentMonth { return }
                guard let target = Calendar.current.date(byAdding: .month, value: step, to: model.selectedMonth)
                else { return }
                Task { await model.select(month: target) }
            }
    }

    private func monthTotal(_ summary: HomeSummary) -> some View {
        let parts = Money.split(summary.monthTotal)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("Витрачено в \(summary.monthName)")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.ink2)
                if !model.isCurrentMonth {
                    Button("Цей місяць") { Task { await model.select(month: .now) } }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.accentText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Theme.accentSoft, in: Capsule())
                }
            }

            let whole = Text(parts.whole).foregroundStyle(Theme.ink)
            let cents = Text(parts.cents).foregroundStyle(Theme.ink3)
            let sign = Text(" " + BaseCurrency.symbol).font(.system(size: 34, weight: .semibold)).foregroundStyle(Theme.ink3)
            Text("\(whole)\(cents)\(sign)")
                .font(.system(size: 58, weight: .semibold))
                .monospacedDigit()
                .tracking(-2)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            HStack(spacing: 8) {
                if let change = summary.changePercent {
                    let isDown = change <= 0
                    HStack(spacing: 2) {
                        Image(systemName: isDown ? "arrow.down.right" : "arrow.up.right")
                            .font(.system(size: 12, weight: .bold))
                        Text("\(abs(change))%")
                            .monospacedDigit()
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isDown ? Theme.green : Theme.redText)
                    .padding(.vertical, 4)
                    .padding(.leading, 6)
                    .padding(.trailing, 9)
                    .background(isDown ? Theme.greenSoft : Theme.redSoft, in: Capsule())

                    Text("ніж у \(summary.previousMonthName) · \(summary.entriesCount) \(Plural.records(summary.entriesCount))")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.ink2)
                } else {
                    Text("\(summary.entriesCount) \(Plural.records(summary.entriesCount))")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.ink2)
                }
            }
            .padding(.top, 4)

            if summary.missingRateCount > 0 {
                Label("ще \(summary.missingRateCount) \(Plural.records(summary.missingRateCount)) без курсу — не в сумі",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.warn)
            }
        }
    }

    private var quickActions: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button(action: onWrite) {
                    Label("Написати", systemImage: "bubble.left.fill")
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .foregroundStyle(.white)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .shadow(color: Theme.accent.opacity(0.45), radius: 10, y: 8)
                }
                Button(action: onScanReceipt) {
                    Label {
                        Text("Фото чека").foregroundStyle(Theme.ink)
                    } icon: {
                        Image(systemName: "doc.viewfinder").foregroundStyle(Theme.accentText)
                    }
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .card(radius: 20)
                }
            }
            .font(.system(size: 16, weight: .semibold))
            .buttonStyle(.plain)
            .opacity(model.isOffline ? 0.45 : 1)
            .disabled(model.isOffline)

            if model.isOffline {
                Text("Агент і сканер чеків працюють лише з сервером. Витрату вручну («+» у Витратах) можна додати й зараз: вона відлетить, щойно сервер відповість.")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink2)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

struct EmptyHomeCard: View {
    var onExample: (String) -> Void

    private let examples = ["кава 3,50 €", "Bolt додому 186 грн", "Billa 486 крон"]

    var body: some View {
        VStack(spacing: 10) {
            AgentAvatar(size: 64)
                .shadow(color: Theme.accent.opacity(0.5), radius: 13, y: 10)
            Text("Тут з'являться витрати")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.ink)
                .padding(.top, 6)
            Text("Напиши агенту, що купив, або сфотографуй чек. Ось приклади:")
                .font(.system(size: 15))
                .foregroundStyle(Theme.ink2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 270)
            FlowLayout(spacing: 8) {
                ForEach(examples, id: \.self) { example in
                    Button(example) { onExample(example) }
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(Theme.card2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .buttonStyle(.plain)
                }
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.top, 26)
        .padding(.bottom, 20)
        .card()
    }
}

struct ServerOfflineBanner: View {
    let cachedAt: Date?
    var onRetry: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "icloud.slash")
                .font(.system(size: 20))
                .foregroundStyle(Theme.warn)
            VStack(alignment: .leading, spacing: 1) {
                Text("Немає зв'язку з сервером")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.ink2)
            }
            Spacer(minLength: 8)
            Button("Повторити", action: onRetry)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.accentText)
        }
        .padding(.vertical, 10)
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .background(Theme.warnSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.warn.opacity(0.3)))
    }

    private var subtitle: String {
        guard let cachedAt else { return "Дані можуть бути неактуальні" }
        return "Показуємо збережене \(OfflineText.time(cachedAt))"
    }
}

struct CategoriesCard: View {
    let items: [CategoryTotal]
    var onOpenReports: () -> Void = {}

    private var total: Double { items.reduce(0) { $0 + $1.total } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Категорії")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button("Звіти", action: onOpenReports)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.accentText)
            }

            shareBar

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())],
                      alignment: .leading, spacing: 8) {
                ForEach(items.prefix(4)) { item in
                    HStack(spacing: 8) {
                        Circle().fill(item.category.color).frame(width: 8, height: 8)
                        Text(item.category.title)
                            .foregroundStyle(Theme.ink2)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(Money.format(item.total))
                            .fontWeight(.semibold)
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                    }
                    .font(.system(size: 14))
                }
            }
        }
        .padding(EdgeInsets(top: 16, leading: 16, bottom: 14, trailing: 16))
        .card()
    }

    private var shareBar: some View {
        GeometryReader { geo in
            let spacing: CGFloat = 3
            let available = geo.size.width - spacing * CGFloat(max(items.count - 1, 0))
            HStack(spacing: spacing) {
                ForEach(items) { item in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(item.category.color)
                        .frame(width: max(6, available * item.total / max(total, 1)))
                }
            }
        }
        .frame(height: 12)
    }
}

struct OfflineBanner: View {
    let message: String
    var onRetry: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.warn)
            Text(message)
                .font(.system(size: 14))
                .foregroundStyle(Theme.ink)
            Spacer(minLength: 8)
            Button("Ще раз", action: onRetry)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.accentText)
        }
        .padding(14)
        .background(Theme.warnSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct RecentSection: View {
    let expenses: [Expense]
    var onOpenAll: () -> Void = {}
    var onOpen: (Expense) -> Void = { _ in }
    var onRepeat: (Expense) -> Void = { _ in }
    var onAsk: (String) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Останні")
                    .font(.system(size: 20, weight: .bold))
                    .tracking(-0.4)
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button("Усі", action: onOpenAll)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.accentText)
            }

            if expenses.isEmpty {
                Text("Цього місяця ще немає витрат. Напиши агенту, що купив 🙂")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .card()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(expenses.enumerated()), id: \.element.id) { index, expense in
                        if index > 0 {
                            Rectangle().fill(Theme.line).frame(height: 1)
                        }
                        Button { onOpen(expense) } label: {
                            ExpenseRow(expense: expense)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .expenseContextMenu(expense,
                                            onOpen: { onOpen(expense) },
                                            onRepeat: { onRepeat(expense) },
                                            onAsk: { onAsk(ExpenseActions.question(about: expense)) })
                    }
                }
                .card()
            }
        }
    }
}

struct ExpenseRow: View {
    enum Style {
        case home
        case list
    }

    let expense: Expense
    var style: Style = .home

    private var subtitle: String {
        switch style {
        case .home:
            return [expense.merchant, DayText.short(expense.spentOn)]
                .compactMap { $0 }
                .joined(separator: " · ")
        case .list:
            var parts = [expense.merchant ?? expense.category.title]
            if expense.quantity > 1 { parts.append("\(expense.quantity) шт") }
            return parts.joined(separator: " · ")
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: expense.category)
            VStack(alignment: .leading, spacing: 1) {
                Text(expense.item)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink2)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                Text(Money.format(expense.amount, expense.currency))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(baseHint)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.ink2)
            }
            .monospacedDigit()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    private var baseHint: String {
        guard expense.currency != BaseCurrency.code else { return " " }
        guard let base = expense.baseAmount else { return "≈ \(BaseCurrency.symbol) уточнюється" }
        return "≈ " + Money.format(base)
    }
}

#Preview("Світла") {
    HomeView(model: HomeViewModel(api: nil, summary: .demo))
}

#Preview("Темна") {
    HomeView(model: HomeViewModel(api: nil, summary: .demo))
        .preferredColorScheme(.dark)
}
