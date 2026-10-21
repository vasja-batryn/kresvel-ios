import SwiftUI

struct GoalsView: View {
    @State private var overview: GoalsDTO?
    @State private var adding = false
    @State private var depositing: GoalDTO?
    @State private var errorMessage: String?
    private let api = APIClient()

    var body: some View {
        List {
            if let overview {
                Section { GoalsVerdict(overview: overview) }
                if overview.goals.isEmpty {
                    Section {
                        Text("Цілей ще немає. Натисни «+»: назва, сума і строк — далі я порахую, скільки відкладати щомісяця.")
                            .font(.system(size: 14)).foregroundStyle(Theme.ink2)
                    }
                }
                ForEach(overview.goals) { goal in
                    Section {
                        GoalRow(goal: goal)
                        if !goal.done {
                            Button("Відкласти") { depositing = goal }
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Theme.accentText)
                        }
                    }
                    .swipeActions {
                        Button("Видалити", role: .destructive) { Task { await delete(goal) } }
                    }
                    .contextMenu {
                        Button("Видалити ціль", systemImage: "trash", role: .destructive) { Task { await delete(goal) } }
                    }
                }
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(Theme.redText) }
            }
        }
        .overlay { if overview == nil && errorMessage == nil { ProgressView() } }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Цілі")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Нова ціль")
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $adding) { NewGoalSheet { Task { await load() } } }
        .sheet(item: $depositing) { goal in
            DepositSheet(goal: goal) { amount in
                Task {
                    do { overview = try await api.deposit(goalId: goal.id, amount: amount) }
                    catch { errorMessage = error.localizedDescription }
                }
            }
            .presentationDetents([.height(260)])
        }
    }

    private func load() async {
        do {
            overview = try await api.goals()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ goal: GoalDTO) async {
        do {
            try await api.deleteGoal(id: goal.id)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct GoalsVerdict: View {
    let overview: GoalsDTO

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 14))
            .foregroundStyle(color)
    }

    private var text: String {
        let needed = Money.format(overview.monthlyNeededTotal, overview.currency)
        guard let usual = overview.usualMonthlySavings else {
            return "Щоб сказати, чи встигаєш, запиши доходи хоча б за один повний місяць."
        }
        let usualText = Money.format(usual, overview.currency)
        switch overview.verdict {
        case "on_track": return "Встигаєш: на всі цілі треба \(needed) на місяць, а відкладаєш у середньому \(usualText)."
        case "behind":
            let short = Money.format(overview.shortfall ?? 0, overview.currency)
            return "Бракує \(short) на місяць: треба \(needed), а відкладаєш у середньому \(usualText)."
        default: return "Відкладаєш у середньому \(usualText) на місяць."
        }
    }

    private var symbol: String {
        switch overview.verdict {
        case "on_track": "checkmark.seal.fill"
        case "behind":   "exclamationmark.triangle.fill"
        default:         "info.circle"
        }
    }

    private var color: Color {
        switch overview.verdict {
        case "on_track": Theme.green
        case "behind":   Theme.warn
        default:         Theme.ink2
        }
    }
}

struct GoalRow: View {
    let goal: GoalDTO

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(goal.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.ink)
                Spacer()
                Text(goal.done ? "Досягнуто 🎉" : "\(goal.percent)%")
                    .font(.system(size: 14, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(goal.done ? Theme.green : Theme.accentText)
            }
            ProgressView(value: goal.progress).tint(goal.done ? Theme.green : Theme.accent)
            Text("\(Money.format(goal.saved, goal.currency)) з \(Money.format(goal.target, goal.currency))")
                .font(.system(size: 13)).monospacedDigit().foregroundStyle(Theme.ink2)
            if let details { Text(details).font(.system(size: 13)).foregroundStyle(Theme.ink2) }
        }
        .padding(.vertical, 4)
    }

    private var details: String? {
        guard !goal.done else { return nil }
        var parts: [String] = []
        if let deadline = goal.deadline, let monthly = goal.monthlyNeeded {
            parts.append("до \(ReportDates.dayMonth(deadline)): \(Money.format(monthly, goal.currency)) на місяць")
        }
        if let eta = goal.eta {
            parts.append("за звичного темпу — \(ReportDates.monthYear(eta).lowercased())")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

struct GoalsCard: View {
    let overview: GoalsDTO
    var onOpen: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Цілі").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.ink)
                Spacer()
                Button("Усі", action: onOpen).font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.accentText)
            }
            ForEach(overview.goals.filter { !$0.done }.prefix(2)) { goal in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(goal.title).font(.system(size: 14)).foregroundStyle(Theme.ink)
                        Spacer()
                        Text("\(goal.percent)%").font(.system(size: 13, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(Theme.accentText)
                    }
                    ProgressView(value: goal.progress).tint(Theme.accent)
                }
            }
            if overview.verdict == "behind", let short = overview.shortfall {
                Label("Бракує \(Money.format(short, overview.currency)) на місяць", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.warn)
            }
        }
        .padding(16)
        .card()
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
    }
}

struct NewGoalSheet: View {
    var onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var target: Decimal?
    @State private var hasDeadline = true
    @State private var deadline = Calendar.current.date(byAdding: .month, value: 6, to: .now) ?? .now
    @State private var errorMessage: String?
    private let api = APIClient()

    var body: some View {
        NavigationStack {
            Form {
                TextField("Назва, напр. Відпустка", text: $title)
                HStack {
                    TextField("Сума", value: $target, format: .number).keyboardType(.decimalPad)
                    Text(BaseCurrency.symbol).foregroundStyle(Theme.ink2)
                }
                Toggle("Є строк", isOn: $hasDeadline)
                if hasDeadline {
                    DatePicker("До", selection: $deadline, in: Date.now..., displayedComponents: .date)
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(Theme.redText) }
            }
            .navigationTitle("Нова ціль")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Зберегти") { Task { await save() } }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || (target ?? 0) <= 0)
                }
            }
        }
    }

    private func save() async {
        guard let target else { return }
        do {
            try await api.addGoal(title: title.trimmingCharacters(in: .whitespaces), target: target,
                                  deadline: hasDeadline ? deadline : nil)
            onSaved()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct DepositSheet: View {
    let goal: GoalDTO
    var onSave: (Decimal) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var amount: Decimal?
    @State private var withdraw = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(goal.title).font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.ink)
            Picker("", selection: $withdraw) {
                Text("Відкласти").tag(false)
                Text("Забрати").tag(true)
            }
            .pickerStyle(.segmented)
            HStack {
                TextField("Сума", value: $amount, format: .number)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 28, weight: .semibold))
                Text(BaseCurrency.symbol).font(.system(size: 22)).foregroundStyle(Theme.ink2)
            }
            Button {
                if let amount, amount > 0 { onSave(withdraw ? -amount : amount) }
                dismiss()
            } label: {
                Text(withdraw ? "Забрати" : "Відкласти").font(.system(size: 17, weight: .semibold)).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled((amount ?? 0) <= 0)
        }
        .padding(20)
    }
}
