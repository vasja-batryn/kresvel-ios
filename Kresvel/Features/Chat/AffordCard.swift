import SwiftUI

struct AffordCard: View {
    let afford: AffordDTO

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(color)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.ink)
                    Text(subtitle).font(.system(size: 13)).foregroundStyle(Theme.ink2)
                }
                Spacer()
            }

            if let budget = afford.budget {
                BudgetForecastBar(budget: budget, color: color)
                legend(budget)
            } else if let usual = afford.usualMonth, usual > 0 {
                row("Зазвичай на місяць", Money.format(usual, afford.baseCurrency))
                if let spent = afford.spentThisMonth {
                    row("Уже цього місяця", Money.format(spent, afford.baseCurrency))
                }
            }

            if afford.subscriptionsDue.count > 0 {
                row("Ще спишуть підписки", Money.format(afford.subscriptionsDue.total, afford.baseCurrency))
            }
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(color.opacity(0.35), lineWidth: 1))
    }

    private func legend(_ budget: AffordDTO.Budget) -> some View {
        VStack(spacing: 6) {
            row("Після покупки лишиться", Money.format(budget.leftAfter, budget.currency),
                valueColor: budget.leftAfter < 0 ? Theme.redText : Theme.ink)
            row("До кінця місяця за звичним темпом", Money.format(budget.projectedEnd, budget.currency),
                valueColor: budget.projectedEnd > budget.limit ? Theme.warn : Theme.ink)
        }
    }

    private func row(_ label: String, _ value: String, valueColor: Color = Theme.ink) -> some View {
        HStack {
            Text(label).foregroundStyle(Theme.ink2)
            Spacer()
            Text(value).fontWeight(.semibold).monospacedDigit().foregroundStyle(valueColor)
        }
        .font(.system(size: 14))
    }

    private var what: String {
        let name = afford.item.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "Покупка"
        return "\(name) · \(Money.format(afford.price, afford.currency))"
    }

    private var title: String {
        switch afford.verdict {
        case .yes:      "Вкладаєшся"
        case .tight:    "Впритул"
        case .no:       "Вийдеш за бюджет"
        case .noBudget: "Бюджету на це немає"
        }
    }

    private var subtitle: String {
        guard let category = afford.category else { return what }
        return "\(what) · \(category.title)"
    }

    private var symbol: String {
        switch afford.verdict {
        case .yes:      "checkmark.circle.fill"
        case .tight:    "exclamationmark.circle.fill"
        case .no:       "xmark.circle.fill"
        case .noBudget: "questionmark.circle.fill"
        }
    }

    private var color: Color {
        switch afford.verdict {
        case .yes:      Theme.green
        case .tight:    Theme.warn
        case .no:       Theme.red
        case .noBudget: Theme.ink3
        }
    }
}

struct BudgetForecastBar: View {
    let budget: AffordDTO.Budget
    let color: Color

    private var rest: Decimal { max(budget.projectedEnd - budget.spent - budget.price, 0) }
    private var scale: Double { max(Double(truncating: max(budget.projectedEnd, budget.limit) as NSDecimalNumber), 0.01) }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let part = { (value: Decimal) in width * Double(truncating: value as NSDecimalNumber) / scale }
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.card2)
                HStack(spacing: 0) {
                    Rectangle().fill(Theme.ink3).frame(width: part(budget.spent))
                    Rectangle().fill(color).frame(width: part(budget.price))
                    Rectangle().fill(color.opacity(0.3)).frame(width: part(rest))
                }
                .clipShape(Capsule())
                Rectangle()
                    .fill(Theme.ink)
                    .frame(width: 2, height: 18)
                    .offset(x: min(part(budget.limit), width - 2))
            }
        }
        .frame(height: 12)
        .padding(.vertical, 3)
    }
}
