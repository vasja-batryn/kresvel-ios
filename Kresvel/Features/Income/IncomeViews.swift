import SwiftUI

struct IncomeRow: View {
    let income: ProposedIncomeDTO

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: IncomeKind.symbol(income.kind))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.green)
                .frame(width: 36, height: 36)
                .background(Theme.green.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(income.title).font(.system(size: 16)).foregroundStyle(Theme.ink)
                Text("\(IncomeKind.title(income.kind)) · \(DayText.short(income.receivedOn))")
                    .font(.system(size: 13)).foregroundStyle(Theme.ink2)
            }
            Spacer()
            Text("+\(Money.format(income.amount, income.currency))")
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.green)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

struct BalanceCard: View {
    let balance: BalanceDTO
    var onOpen: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Баланс").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.ink)
                Spacer()
                Button("Доходи", action: onOpen)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.accentText)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(Money.format(balance.left, balance.currency))
                    .font(.system(size: 28, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(balance.left < 0 ? Theme.redText : Theme.ink)
                Text(balance.daysToPayday != nil ? "лишилось до зарплати" : "лишилось цього місяця")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink2)
            }
            if let days = balance.daysToPayday {
                Text(paydayText(days))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink2)
            }
            HStack(spacing: 16) {
                stat("Дохід за місяць", Money.format(balance.month.income, balance.currency), Theme.green)
                stat("Витрачено", Money.format(balance.month.spent, balance.currency), Theme.ink)
                if let rate = balance.month.savingsRate {
                    stat("Відкладено", "\(rate)%", rate < 0 ? Theme.redText : Theme.accentText)
                }
            }
        }
        .padding(16)
        .card()
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
    }

    private func paydayText(_ days: Int) -> String {
        var text = "\(days) \(Plural.days(days)) до зарплати"
        if let perDay = balance.perDay { text += " · \(Money.format(perDay, balance.currency)) на день" }
        if balance.left < 0 { text += " · витрати більші за дохід" }
        return text
    }

    private func stat(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 11)).foregroundStyle(Theme.ink2)
            Text(value).font(.system(size: 14, weight: .semibold)).monospacedDigit().foregroundStyle(color)
        }
    }
}

struct IncomesView: View {
    var onChanged: () -> Void = {}
    @State private var incomes: [IncomeDTO]?
    @State private var adding = false
    @State private var errorMessage: String?
    private let api = APIClient()

    var body: some View {
        List {
            if let incomes, incomes.isEmpty {
                Section {
                    Text("Доходів ще немає. Скажи агенту «прийшла зарплата 2400» або натисни «+». Із зарплатою з'явиться «скільки лишилось до наступної».")
                        .font(.system(size: 14)).foregroundStyle(Theme.ink2)
                }
            }
            ForEach(incomes ?? []) { income in
                HStack {
                    Image(systemName: IncomeKind.symbol(income.kind)).foregroundStyle(Theme.green).frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(income.title).font(.system(size: 16)).foregroundStyle(Theme.ink)
                        Text("\(IncomeKind.title(income.kind)) · \(ReportDates.dayMonth(income.receivedOn))")
                            .font(.system(size: 13)).foregroundStyle(Theme.ink2)
                    }
                    Spacer()
                    Text("+\(Money.format(income.amount, income.currency))")
                        .font(.system(size: 16, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.green)
                }
            }
            .onDelete { offsets in
                guard let index = offsets.first, let income = incomes?[index] else { return }
                Task { await delete(income) }
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(Theme.redText) }
            }
        }
        .overlay { if incomes == nil && errorMessage == nil { ProgressView() } }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Доходи")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Додати дохід")
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $adding) {
            AddIncomeSheet { Task { await load(); onChanged() } }
        }
    }

    private func load() async {
        do {
            incomes = try await api.incomes()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ income: IncomeDTO) async {
        do {
            try await api.deleteIncome(id: income.id)
            await load()
            onChanged()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct AddIncomeSheet: View {
    var onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = "Зарплата"
    @State private var amount: Decimal?
    @State private var currency = BaseCurrency.code
    @State private var kind = "salary"
    @State private var receivedOn = Date.now
    @State private var errorMessage: String?
    private let api = APIClient()

    var body: some View {
        NavigationStack {
            Form {
                Picker("Тип", selection: $kind) {
                    ForEach(IncomeKind.all, id: \.key) { Text($0.title).tag($0.key) }
                }
                .onChange(of: kind) { _, new in
                    if IncomeKind.all.contains(where: { $0.title == title }) { title = IncomeKind.title(new) }
                }
                TextField("Назва", text: $title)
                HStack {
                    TextField("Сума", value: $amount, format: .number).keyboardType(.decimalPad)
                    Picker("Валюта", selection: $currency) {
                        ForEach(BaseCurrency.all, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                }
                DatePicker("Дата", selection: $receivedOn, displayedComponents: .date)
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(Theme.redText)
                }
            }
            .navigationTitle("Новий дохід")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Зберегти") { Task { await save() } }
                        .disabled((amount ?? 0) <= 0 || title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func save() async {
        guard let amount else { return }
        do {
            try await api.addIncome(ProposedIncomeDTO(title: title.trimmingCharacters(in: .whitespaces), amount: amount,
                                                      currency: currency, kind: kind, receivedOn: receivedOn))
            onSaved()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
