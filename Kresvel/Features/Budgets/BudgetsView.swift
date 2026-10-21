import SwiftUI

struct BudgetsView: View {
    var onChanged: () -> Void = {}

    @State private var budgets: [BudgetDTO] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var editing: BudgetEditTarget?
    private let api = APIClient()

    private var freeCategories: [ExpenseCategory] {
        let used = Set(budgets.map(\.category))
        return ExpenseCategory.ordered.filter { !used.contains($0) }
    }

    var body: some View {
        List {
            if !budgets.isEmpty {
                Section {
                    ForEach(budgets) { budget in
                        Button { editing = .edit(budget) } label: { BudgetRow(budget: budget) }
                            .buttonStyle(.plain)
                    }
                    .onDelete { offsets in
                        guard let index = offsets.first else { return }
                        Task { await delete(budgets[index]) }
                    }
                } footer: {
                    Text("Рахується з 1-го числа. На 80% агент і кільце попередять, на 100% — кільце червоне.")
                }
            }

            Section {
                Button { editing = .new } label: {
                    Label("Додати бюджет", systemImage: "plus.circle.fill")
                        .foregroundStyle(Theme.accentText)
                }
                .disabled(freeCategories.isEmpty)
            } footer: {
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(Theme.redText)
                } else if budgets.isEmpty && !isLoading {
                    Text("Наприклад, 250 € на продукти на місяць. Агент теж бачитиме, скільки лишилось.")
                }
            }
        }
        .overlay { if isLoading && budgets.isEmpty { ProgressView() } }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Бюджети")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $editing) { target in
            BudgetEditSheet(target: target, freeCategories: freeCategories) { saved in
                if let index = budgets.firstIndex(where: { $0.category == saved.category }) {
                    budgets[index] = saved
                } else {
                    budgets.append(saved)
                }
                onChanged()
            }
            .presentationDetents([.large])
        }
    }

    private func load() async {
        defer { isLoading = false }
        do {
            budgets = try await api.budgets()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ budget: BudgetDTO) async {
        do {
            try await api.deleteBudget(category: budget.category)
            budgets.removeAll { $0.category == budget.category }
            onChanged()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

enum BudgetEditTarget: Identifiable {
    case new
    case edit(BudgetDTO)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let budget): budget.id
        }
    }
}

struct BudgetRow: View {
    let budget: BudgetDTO

    var body: some View {
        HStack(spacing: 14) {
            BudgetRing(budget: budget, size: 46, lineWidth: 5) {
                Image(systemName: budget.category.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(budget.category.color)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(budget.category.title).font(.system(size: 16)).foregroundStyle(Theme.ink)
                Text("\(Money.format(budget.spent, budget.currency)) з \(Money.format(budget.limit, budget.currency))")
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink2)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(budget.percent)%")
                    .font(.system(size: 16, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(budget.level.textColor)
                Text(leftText)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.ink2)
            }
        }
        .padding(.vertical, 4)
    }

    private var leftText: String {
        budget.left >= 0
            ? "лишилось \(Money.format(budget.left, budget.currency))"
            : "понад ліміт \(Money.format(-budget.left, budget.currency))"
    }
}

struct BudgetRing<Content: View>: View {
    let budget: BudgetDTO
    var size: CGFloat = 56
    var lineWidth: CGFloat = 6
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            Circle().stroke(Theme.card2, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: budget.progress)
                .stroke(budget.level.ringColor(for: budget.category),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            content
        }
        .frame(width: size, height: size)
        .animation(.snappy, value: budget.progress)
    }
}

extension BudgetDTO.Level {
    func ringColor(for category: ExpenseCategory) -> Color {
        switch self {
        case .ok:      category.color
        case .warning: Theme.warn
        case .over:    Theme.red
        }
    }

    var textColor: Color {
        switch self {
        case .ok:      Theme.ink
        case .warning: Theme.warn
        case .over:    Theme.redText
        }
    }
}

struct BudgetEditSheet: View {
    let target: BudgetEditTarget
    let freeCategories: [ExpenseCategory]
    var onSaved: (BudgetDTO) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var category: ExpenseCategory?
    @State private var amountText = ""
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var isFocused: Bool
    private let api = APIClient()

    private var existing: BudgetDTO? {
        if case .edit(let budget) = target { return budget }
        return nil
    }

    private var currency: String { existing?.currency ?? BaseCurrency.code }

    private var amount: Decimal? {
        let text = amountText.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")), value > 0 else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if existing == nil {
                        Text("Категорія").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink2)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                            ForEach(freeCategories) { item in
                                Button { category = item } label: { chip(item) }
                                    .buttonStyle(.plain)
                            }
                        }
                    } else if let category {
                        HStack(spacing: 12) {
                            CategoryIcon(category: category, size: 40)
                            Text(category.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.ink)
                        }
                    }

                    Text("Ліміт на місяць").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink2)
                    HStack {
                        TextField("250", text: $amountText)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 28, weight: .semibold))
                            .monospacedDigit()
                            .focused($isFocused)
                        Text(Money.symbols[currency] ?? currency)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(Theme.ink2)
                    }
                    .padding(14)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    if let errorMessage {
                        Text(errorMessage).font(.system(size: 13)).foregroundStyle(Theme.redText)
                    }
                }
                .padding(20)
            }
            .background(Theme.bg)
            .navigationTitle(existing == nil ? "Новий бюджет" : "Змінити ліміт")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Зберегти") { Task { await save() } }
                            .disabled(category == nil || amount == nil)
                    }
                }
            }
            .onAppear {
                if let existing {
                    category = existing.category
                    amountText = "\(existing.limit)".replacingOccurrences(of: ".", with: ",")
                } else {
                    category = freeCategories.first
                }
                isFocused = true
            }
        }
    }

    private func chip(_ item: ExpenseCategory) -> some View {
        let isSelected = item == category
        return HStack(spacing: 6) {
            Image(systemName: item.symbol).foregroundStyle(item.color)
            Text(item.title).lineLimit(1).foregroundStyle(Theme.ink)
        }
        .font(.system(size: 14, weight: .medium))
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity)
        .background(isSelected ? item.color.opacity(0.18) : Theme.card,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(isSelected ? item.color : .clear, lineWidth: 1.5))
    }

    private func save() async {
        guard let category, let amount else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let saved = try await api.setBudget(category: category, limit: amount, currency: currency)
            onSaved(saved)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct BudgetsCard: View {
    let budgets: [BudgetDTO]
    var onOpen: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Бюджети")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button("Усі", action: onOpen)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.accentText)
            }
            if let warning {
                Label(warning.text, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(warning.color)
            }
            HStack(alignment: .top, spacing: 0) {
                ForEach(budgets.sorted { $0.percent > $1.percent }.prefix(4)) { budget in
                    VStack(spacing: 6) {
                        BudgetRing(budget: budget, size: 56, lineWidth: 6) {
                            Text("\(budget.percent)%")
                                .font(.system(size: 13, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(budget.level.textColor)
                        }
                        Text(budget.category.title)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.ink2)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(EdgeInsets(top: 16, leading: 16, bottom: 14, trailing: 16))
        .card()
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
    }

    private var warning: (text: String, color: Color)? {
        let over = budgets.filter { $0.level == .over }
        let near = budgets.filter { $0.level == .warning }
        if let first = over.first {
            return (over.count == 1 ? "\(first.category.title): ліміт перевищено" : "Перевищено бюджетів: \(over.count)", Theme.redText)
        }
        if let first = near.first {
            return (near.count == 1 ? "\(first.category.title): витрачено \(first.percent)%" : "Майже вичерпано: \(near.count)", Theme.warn)
        }
        return nil
    }
}

struct BudgetAlertBanner: View {
    let budget: BudgetDTO

    var body: some View {
        HStack(spacing: 10) {
            BudgetRing(budget: budget, size: 30, lineWidth: 4) { EmptyView() }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(budget.level.textColor)
                Text("\(Money.format(budget.spent, budget.currency)) з \(Money.format(budget.limit, budget.currency))")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink2)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(budget.level == .over ? Theme.redSoft : Theme.warnSoft,
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var title: String {
        budget.level == .over
            ? "\(budget.category.title): бюджет перевищено"
            : "\(budget.category.title): витрачено \(budget.percent)% бюджету"
    }
}
