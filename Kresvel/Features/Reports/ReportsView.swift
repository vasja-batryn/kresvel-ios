import SwiftUI
import Charts

struct ReportsView: View {
    @Bindable var model: ReportsViewModel
    var onScanReceipt: () -> Void = {}

    @State private var rawSelection: Date?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Звіти")
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-1)
                    .foregroundStyle(Theme.ink)

                Picker("Період", selection: $model.period) {
                    ForEach(ReportPeriod.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)

                periodNavigation

                if let error = model.errorMessage {
                    OfflineBanner(message: error) { Task { await model.load() } }
                }

                if model.isEmpty {
                    if model.isLoading {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 240)
                    } else {
                        EmptyReport(onScanReceipt: onScanReceipt)
                    }
                } else {
                    switch model.period {
                    case .month: monthContent
                    case .week:  weekContent
                    case .year:  yearContent
                    }
                    if model.missingRateCount > 0 {
                        Label("\(model.missingRateCount) \(Plural.records(model.missingRateCount)) без курсу НБУ не враховано", systemImage: "clock")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.ink2)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .background(Theme.bg)
        .environment(\.locale, Locale(identifier: "uk_UA"))
        .task { await model.load() }
        .refreshable { await model.load() }
        .onChange(of: model.period) { Task { await model.periodChanged() } }
        .onChange(of: rawSelection) { _, date in
            if let date { model.selectedDay = date }
        }
    }

    private var periodNavigation: some View {
        HStack {
            Button { Task { await model.move(by: -1) } } label: {
                Image(systemName: "chevron.left")
                    .foregroundStyle(Theme.accentText)
                    .frame(width: 44, height: 36)
            }
            .accessibilityLabel("Попередній період")
            Spacer()
            Text(model.title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
            Spacer()
            Button { Task { await model.move(by: 1) } } label: {
                Image(systemName: "chevron.right")
                    .foregroundStyle(model.canGoForward ? Theme.accentText : Theme.ink3)
                    .frame(width: 44, height: 36)
            }
            .disabled(!model.canGoForward)
            .accessibilityLabel("Наступний період")
        }
        .font(.system(size: 20, weight: .semibold))
        .buttonStyle(.plain)
        .animation(.snappy, value: model.title)
    }

    private var monthContent: some View {
        VStack(spacing: 14) {
            VStack(spacing: 14) {
                donut
                VStack(spacing: 0) {
                    ForEach(model.byCategory) { item in
                        CategoryShareRow(item: item, share: item.total / max(model.total, 0.01))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 8)
            .card()

            ChartCard(title: "По днях", trailing: "сер. \(Money.format(model.average)) / день") {
                dailyChart
            }

            if !model.topMerchants.isEmpty {
                TopMerchantsCard(items: model.topMerchants)
            }
        }
    }

    private var donut: some View {
        Chart(model.byCategory) { item in
            SectorMark(angle: .value("Сума", item.total), innerRadius: .ratio(0.72), angularInset: 1.5)
                .cornerRadius(3)
                .foregroundStyle(item.category.color)
        }
        .chartLegend(.hidden)
        .frame(width: 176, height: 176)
        .chartBackground { _ in
            VStack(spacing: 1) {
                Text("Разом")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.ink2)
                Text(Money.format(model.total))
                    .font(.system(size: 21, weight: .bold))
                    .tracking(-0.4)
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .minimumScaleFactor(0.6)
                ChangeText(percent: model.changePercent, label: model.compareLabel, size: 12)
            }
            .frame(width: 118)
        }
    }

    private var dailyChart: some View {
        Chart {
            ForEach(model.bars) { bar in
                BarMark(x: .value("День", bar.date, unit: .day), y: .value("Сума", bar.total))
                    .cornerRadius(3)
                    .foregroundStyle(model.isHighlighted(bar) ? Theme.accent : Theme.accent.opacity(0.3))
            }
            if model.average > 0 {
                RuleMark(y: .value("Середнє", model.average))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    .foregroundStyle(Theme.accentText.opacity(0.7))
                    .annotation(position: .trailing, alignment: .center) {
                        Text("сер")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.accentText)
                    }
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: 5)) { _ in
                AxisValueLabel(format: .dateTime.day())
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 2)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                AxisValueLabel()
            }
        }
        .frame(height: 150)
    }

    private var weekContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            BigTotal(total: model.total) {
                ChangeText(percent: model.changePercent, label: model.compareLabel, size: 13)
            }

            Chart(model.bars) { bar in
                let isSelected = model.isHighlighted(bar)
                BarMark(x: .value("День", bar.date, unit: .day), y: .value("Сума", bar.total), width: .ratio(0.72))
                    .cornerRadius(10)
                    .foregroundStyle(isSelected ? Theme.accent : Theme.accent.opacity(0.26))
                    .annotation(position: .top, spacing: 6,
                                overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        if isSelected && bar.total > 0 {
                            Text("\(ReportDates.weekdayDay(bar.date)) · \(Money.format(bar.total))")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.bg)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Theme.ink, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                    }
            }
            .chartXSelection(value: $rawSelection)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
                }
            }
            .chartYAxis(.hidden)
            .chartYScale(domain: .automatic(includesZero: true))
            .frame(height: 220)
            .padding(16)
            .card()

            if let bar = model.selectedBar, bar.total > 0 {
                SelectedDayCard(date: bar.date, total: bar.total, expenses: model.expenses(on: bar.date))
            }
        }
    }

    private var yearContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            BigTotal(total: model.total) {
                Text("у середньому \(Money.format(model.average)) / міс")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink2)
            }

            Chart(model.bars) { bar in
                BarMark(x: .value("Місяць", bar.date, unit: .month), y: .value("Сума", bar.total), width: .ratio(0.75))
                    .cornerRadius(7)
                    .foregroundStyle(model.isHighlighted(bar) ? Theme.accent : Theme.accent.opacity(0.26))
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { value in
                    AxisValueLabel(centered: true) {
                        if let date = value.as(Date.self) {
                            Text(ReportDates.monthLetters[model.calendar.component(.month, from: date) - 1])
                        }
                    }
                }
            }
            .chartYAxis(.hidden)
            .frame(height: 190)
            .padding(16)
            .card()

            HStack(spacing: 10) {
                if let month = model.mostExpensiveMonth {
                    StatTile(title: "Найдорожчий", value: ReportDates.month(month.date), detail: Money.format(month.total))
                }
                if let top = model.topCategory {
                    StatTile(title: "Топ категорія", value: top.category.title,
                             detail: "\(Int((top.share * 100).rounded()))% року")
                }
            }
        }
    }
}

private struct BigTotal<Detail: View>: View {
    let total: Double
    @ViewBuilder var detail: Detail

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Money.format(total))
                .font(.system(size: 40, weight: .bold))
                .tracking(-1.4)
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
            detail
        }
        .padding(.horizontal, 4)
    }
}

private struct ChangeText: View {
    let percent: Int?
    let label: String
    var size: CGFloat

    var body: some View {
        if let percent {
            Text("\(percent > 0 ? "+" : percent < 0 ? "−" : "")\(abs(percent))% \(label)")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(percent > 0 ? Theme.redText : percent < 0 ? Theme.green : Theme.ink2)
        }
    }
}

private struct ChartCard<Content: View>: View {
    let title: String
    let trailing: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(trailing)
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink2)
            }
            content
        }
        .padding(16)
        .card()
    }
}

private struct CategoryShareRow: View {
    let item: CategoryTotal
    let share: Double

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack(spacing: 10) {
                CategoryIcon(category: item.category, size: 28)
                Text(item.category.title)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(Int((share * 100).rounded()))%")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink2)
                    .frame(width: 40, alignment: .trailing)
                Text(Money.format(item.total))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(minWidth: 82, alignment: .trailing)
            }
            .monospacedDigit()
            .padding(.vertical, 7)
        }
    }
}

private struct TopMerchantsCard: View {
    let items: [MerchantTotal]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Топ магазинів")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .padding(.bottom, 6)
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                VStack(spacing: 5) {
                    HStack {
                        Text("\(index + 1)").foregroundStyle(Theme.ink2).padding(.trailing, 2)
                        Text(item.name).foregroundStyle(Theme.ink)
                        Spacer()
                        Text(Money.format(item.total)).fontWeight(.semibold).foregroundStyle(Theme.ink)
                    }
                    .font(.system(size: 15))
                    .monospacedDigit()
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.card2)
                            Capsule()
                                .fill(Theme.accent.opacity(1 - Double(index) * 0.14))
                                .frame(width: proxy.size.width * item.total / (items.first?.total ?? 1))
                        }
                    }
                    .frame(height: 6)
                }
                .padding(.vertical, 7)
            }
        }
        .padding(16)
        .card()
    }
}

private struct SelectedDayCard: View {
    let date: Date
    let total: Double
    let expenses: [Expense]

    private var mainCategory: ExpenseCategory {
        Dictionary(grouping: expenses, by: \.category)
            .max { a, b in a.value.compactMap(\.baseAmount).reduce(0, +) < b.value.compactMap(\.baseAmount).reduce(0, +) }?
            .key ?? .other
    }

    private var summary: String {
        let names = expenses.prefix(3).map(\.item).joined(separator: ", ")
        let rest = expenses.count - 3
        return rest > 0 ? "\(names) і ще \(rest)" : names
    }

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: mainCategory, size: 36)
            Text("\(Text("\(ReportDates.weekdayDay(date)):").bold()) \(summary) — \(Money.format(total))")
                .font(.system(size: 14))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .card(radius: 18)
    }
}

private struct StatTile: View {
    let title: String
    let value: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 13)).foregroundStyle(Theme.ink2)
            Text(value).font(.system(size: 18, weight: .bold)).foregroundStyle(Theme.ink)
            Text(detail).font(.system(size: 14)).monospacedDigit().foregroundStyle(Theme.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .card(radius: 20)
    }
}

private struct EmptyReport: View {
    var onScanReceipt: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Circle()
                .stroke(Theme.card2, lineWidth: 24)
                .frame(width: 152, height: 152)
                .overlay {
                    Text("0 \(BaseCurrency.symbol)")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Theme.ink3)
                }
                .padding(12)
            Text("Поки нема що показати")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.ink)
                .padding(.top, 8)
            Text("Додай кілька витрат — і тут з'являться категорії, дні та магазини.")
                .font(.system(size: 15))
                .foregroundStyle(Theme.ink2)
                .multilineTextAlignment(.center)
            Button(action: onScanReceipt) {
                Label("Сфотографувати чек", systemImage: "doc.text.viewfinder")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .frame(height: 48)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .padding(.horizontal, 20)
        .card()
        .padding(.top, 10)
    }
}

#Preview("Місяць") {
    ReportsView(model: ReportsViewModel(api: nil, expenses: MockData.recent))
}

#Preview("Тиждень · темна") {
    let model = ReportsViewModel(api: nil, expenses: MockData.recent)
    model.period = .week
    return ReportsView(model: model).preferredColorScheme(.dark)
}

#Preview("Порожньо") {
    ReportsView(model: ReportsViewModel(api: nil))
}
