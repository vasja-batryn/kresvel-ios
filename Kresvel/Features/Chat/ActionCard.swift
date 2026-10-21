import SwiftUI

struct ActionCard: View {
    let action: PendingAction
    var onConfirm: () -> Void
    var onCancel: () -> Void
    var onRefresh: () -> Void
    var onOpen: (Int) -> Void = { _ in }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = action.remaining(at: context.date)
            switch action.status {
            case .pending where remaining <= 0:
                ExpiredBanner(summary: summary, onRefresh: onRefresh)
            case .pending:
                pendingCard(remaining: remaining)
            case .confirmed:
                VStack(spacing: 8) {
                    ResultBanner(style: confirmedStyle, title: confirmedTitle, subtitle: confirmedSubtitle,
                                 onOpen: action.resultIds.first.map { id in { onOpen(id) } })
                    ForEach(action.budgetAlerts) { BudgetAlertBanner(budget: $0) }
                }
            case .cancelled:
                ResultBanner(style: .cancelled, title: "Скасовано", subtitle: cancelledSubtitle,
                             strikethrough: isStrikethroughOnCancel)
            }
        }
        .animation(.snappy, value: action.status)
    }

    @ViewBuilder
    private func pendingCard(remaining: TimeInterval) -> some View {
        let isDelete: Bool = { if case .delete = action.kind { true } else { false } }()

        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isDelete ? Theme.redText : Theme.ink)
                    .labelStyle(CardTitleLabelStyle(iconColor: isDelete ? Theme.redText : Theme.accentText))
                Spacer()
                TimerPill(remaining: remaining, onRed: isDelete)
            }
            .padding(EdgeInsets(top: 13, leading: 16, bottom: 11, trailing: 14))

            content

            HStack(spacing: 8) {
                CardButton(title: isDelete ? "Залишити" : "Скасувати",
                           background: isDelete ? Theme.card : Theme.card2,
                           foreground: Theme.ink, action: onCancel)
                CardButton(title: confirmTitle,
                           background: isDelete ? Theme.red : Theme.accent,
                           foreground: .white, action: onConfirm)
                    .layoutPriority(1.4)
                    .frame(maxWidth: .infinity)
            }
            .padding(EdgeInsets(top: 4, leading: 12, bottom: 12, trailing: 12))
        }
        .background(isDelete ? Theme.redSoft : Theme.card,
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(borderColor(isDelete: isDelete, remaining: remaining), lineWidth: 1)
        )
        .shadow(color: isDelete ? .clear : Theme.shadow, radius: 12, y: 6)
    }

    private func borderColor(isDelete: Bool, remaining: TimeInterval) -> Color {
        if isDelete { return Theme.red.opacity(0.22) }
        return remaining < 60 ? Theme.warn.opacity(0.35) : Theme.line
    }

    @ViewBuilder
    private var content: some View {
        switch action.kind {
        case .save(let expenses):
            ForEach(expenses) { expense in
                Divider().overlay(Theme.line)
                CardExpenseRow(expense: expense, showsCategory: true)
            }
            if expenses.count > 1 {
                Divider().overlay(Theme.line)
                HStack {
                    Text("Разом · \(DayText.short(expenses[0].spentOn))")
                    Spacer()
                    Text(Money.format(expenses.reduce(Decimal(0)) { $0 + $1.amount }, expenses[0].currency))
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.ink)
                        .monospacedDigit()
                }
                .font(.system(size: 14))
                .foregroundStyle(Theme.ink2)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            ForEach(action.debts, id: \.self) { debt in
                Divider().overlay(Theme.line)
                DebtPreviewRow(debt: debt)
            }

        case .update(let preview):
            Divider().overlay(Theme.line)
            if let expense = preview.expense {
                CardExpenseRow(expense: expense, showsAmount: false)
            } else {
                Text(preview.title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
            }
            Divider().overlay(Theme.line)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(preview.changes) { change in
                    ChangeRow(change: change)
                }
                if let note = preview.note {
                    Text(note)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.ink2)
                }
            }
            .padding(EdgeInsets(top: 10, leading: 16, bottom: 12, trailing: 16))

        case .income(let incomes):
            ForEach(incomes, id: \.self) { income in
                Divider().overlay(Theme.line)
                IncomeRow(income: income)
            }

        case .shared(let partner, let items):
            ForEach(items, id: \.self) { item in
                Divider().overlay(Theme.line)
                SharedProposalRow(item: item, partner: partner)
            }

        case .delete(let expense):
            CardExpenseRow(expense: expense, showsCategory: true)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.horizontal, 12)
            Text("Запис зникне з витрат і звітів.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.ink2)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
        }
    }

    private var title: String {
        switch action.kind {
        case .save(let items) where items.isEmpty: "Записати борг?"
        case .save(let items): items.count == 1 ? "Зберегти витрату?" : "Зберегти \(items.count) \(Plural.expenses(items.count))?"
        case .update:          "Змінити запис?"
        case .delete:          "Видалити запис?"
        case .income(let items): items.count == 1 ? "Записати дохід?" : "Записати доходи (\(items.count))?"
        case .shared(let partner, _): "Записати у спільне з \(partner)?"
        }
    }

    private var icon: String {
        switch action.kind {
        case .save:   "plus.circle.fill"
        case .update: "pencil"
        case .delete: "trash.fill"
        case .income: "arrow.down.circle.fill"
        case .shared: "person.2.fill"
        }
    }

    private var confirmTitle: String {
        switch action.kind {
        case .save:   "Зберегти"
        case .update: "Застосувати"
        case .delete: "Видалити"
        case .income: "Зберегти"
        case .shared: "Зберегти"
        }
    }

    private var summary: String {
        switch action.kind {
        case .save(let items):
            let names = items.map(\.item).joined(separator: ", ")
            let total = Money.format(items.reduce(Decimal(0)) { $0 + $1.amount }, items.first?.currency ?? "EUR")
            return "\(names) · \(total)"
        case .update(let preview):
            return preview.resultText
        case .delete(let expense):
            return "\(expense.merchant ?? expense.item) · \(Money.format(expense.amount, expense.currency))"
        case .income(let items):
            return items.map { "\($0.title) · +\(Money.format($0.amount, $0.currency))" }.joined(separator: ", ")
        case .shared(_, let items):
            return items.map { "\($0.item) · \(Money.format($0.amount, $0.currency))" }.joined(separator: ", ")
        }
    }

    private var confirmedStyle: ResultBanner.Style {
        if case .delete = action.kind { return .deleted }
        return .success
    }

    private var confirmedTitle: String {
        switch action.kind {
        case .save(let items): items.count == 1 ? "Збережено" : "Збережено \(items.count) \(Plural.expenses(items.count))"
        case .update:          "Оновлено"
        case .delete:          "Видалено"
        case .income:          "Дохід записано"
        case .shared:          "Записано у спільне"
        }
    }

    private var confirmedSubtitle: String { summary }

    private var cancelledSubtitle: String {
        switch action.kind {
        case .save:                return summary
        case .update(let preview): return preview.keptText
        case .delete(let expense): return "\(expense.merchant ?? expense.item) залишився у витратах"
        case .income, .shared:     return summary
        }
    }

    private var isStrikethroughOnCancel: Bool {
        switch action.kind {
        case .save, .income, .shared: return true
        default:             return false
        }
    }
}

private struct SharedProposalRow: View {
    let item: ProposedSharedDTO
    let partner: String

    var body: some View {
        let category = ExpenseCategory(rawValue: item.category) ?? .other
        HStack(spacing: 12) {
            Image(systemName: category.symbol)
                .font(.system(size: 14)).foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(category.color, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.item).font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.ink)
                Text("оплата: \(item.paidByMe ? "ти" : partner) · твоя частина \(Money.format(item.myShare, item.currency)) (\(item.mySharePercent)%)")
                    .font(.system(size: 12)).foregroundStyle(Theme.ink2)
            }
            Spacer()
            Text(Money.format(item.amount, item.currency))
                .font(.system(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.ink)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

private struct CardTitleLabelStyle: LabelStyle {
    let iconColor: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 7) {
            configuration.icon
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(iconColor)
            configuration.title
        }
    }
}

private struct TimerPill: View {
    let remaining: TimeInterval
    var onRed = false

    var body: some View {
        let seconds = Int(remaining.rounded(.up))
        let isUrgent = seconds < 60
        HStack(spacing: 3) {
            Image(systemName: "timer").font(.system(size: 12, weight: .semibold))
            Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
        }
        .font(.system(size: 13, weight: isUrgent ? .semibold : .medium))
        .monospacedDigit()
        .foregroundStyle(isUrgent ? Theme.warn : Theme.ink2)
        .padding(.vertical, 4)
        .padding(.leading, 7)
        .padding(.trailing, 9)
        .background(isUrgent ? Theme.warnSoft : (onRed ? Theme.card : Theme.card2), in: Capsule())
    }
}

private struct CardExpenseRow: View {
    let expense: Expense
    var showsCategory = false
    var showsAmount = true

    private var subtitle: String {
        var parts: [String] = []
        if showsCategory { parts.append(expense.category.title) }
        parts.append(DayText.short(expense.spentOn))
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: expense.category, size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text([expense.item, expense.merchant].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.ink2)
            }
            Spacer(minLength: 8)
            if showsAmount {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(Money.format(expense.amount, expense.currency))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    if expense.currency != BaseCurrency.code {
                        Text(expense.baseAmount.map { "≈ " + Money.format($0) } ?? "≈ \(BaseCurrency.symbol) — уточнюється")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.ink2)
                    }
                }
                .monospacedDigit()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

private struct ChangeRow: View {
    let change: FieldChange

    var body: some View {
        HStack(spacing: 6) {
            Text(change.label)
                .font(.system(size: 13))
                .foregroundStyle(Theme.ink2)
                .frame(width: 62, alignment: .leading)
            Text(change.old)
                .strikethrough()
                .foregroundStyle(Theme.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "arrow.right")
                .font(.system(size: 13))
                .foregroundStyle(Theme.ink2)
                .frame(width: 18)
            Text(change.new)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.accentText)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 15))
        .monospacedDigit()
    }
}

private struct CardButton: View {
    let title: String
    let background: Color
    let foreground: Color
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(foreground)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(background, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct ResultBanner: View {
    enum Style { case success, cancelled, deleted }

    let style: Style
    let title: String
    let subtitle: String
    var strikethrough = false
    var onOpen: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 22))
                .foregroundStyle(iconColor)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink2)
                    .strikethrough(strikethrough || style == .deleted)
            }
            Spacer()
            if style == .success, let onOpen {
                Button("Відкрити", action: onOpen)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accentText)
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var symbol: String {
        switch style {
        case .success:   "checkmark.circle.fill"
        case .cancelled: "nosign"
        case .deleted:   "trash.fill"
        }
    }

    private var iconColor: Color {
        switch style {
        case .success:   Theme.green
        case .cancelled: Theme.ink2
        case .deleted:   Theme.redText
        }
    }

    private var background: Color {
        switch style {
        case .success:   Theme.greenSoft
        case .cancelled: Theme.card2
        case .deleted:   Theme.redSoft
        }
    }
}

struct ExpiredBanner: View {
    let summary: String
    var onRefresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Картка застаріла", systemImage: "hourglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.ink2)
            Text(summary)
                .font(.system(size: 14))
                .strikethrough()
                .foregroundStyle(Theme.ink2)
                .monospacedDigit()
            Text("Минуло понад 10 хвилин — дані могли змінитися. Нічого не збережено.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.ink2)
            Button(action: onRefresh) {
                Label("Показати ще раз", systemImage: "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.accentText)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Theme.line2, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        )
    }
}

enum Plural {
    static func records(_ n: Int) -> String {
        let mod10 = n % 10, mod100 = n % 100
        if mod10 == 1 && mod100 != 11 { return "запис" }
        if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "записи" }
        return "записів"
    }

    static func expenses(_ n: Int) -> String {
        let mod10 = n % 10, mod100 = n % 100
        if mod10 == 1 && mod100 != 11 { return "витрату" }
        if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "витрати" }
        return "витрат"
    }
}

struct DebtPreviewRow: View {
    let debt: DebtPreviewDTO

    private var iOwe: Bool { debt.direction == "i_owe" }
    private var color: Color { iOwe ? Theme.warn : Theme.accentText }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(debt.person).font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.ink)
                Text("\(iOwe ? "ти маєш віддати" : "має віддати тобі") · \(debt.item)")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink2)
            }
            Spacer()
            Text(Money.format(debt.amount, debt.currency))
                .font(.system(size: 15, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}
