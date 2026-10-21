import SwiftUI

struct DebtsView: View {
    @State private var people: [PersonDebtsDTO]?
    @State private var errorMessage: String?
    @State private var settling: PersonDebtsDTO?
    private let api = APIClient()

    var body: some View {
        List {
            if let people {
                if people.isEmpty {
                    Section {
                        Text("Ніхто нічого не винен. Скажи агенту «заплатив 60 € за вечерю, половина за Олега» — і борг з'явиться тут.")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.ink2)
                    }
                }
                ForEach(people) { person in
                    Section {
                        ForEach(person.items) { DebtRow(debt: $0) }
                            .onDelete { offsets in
                                guard let index = offsets.first else { return }
                                Task { await settle(debtId: person.items[index].id) }
                            }
                        Button("Розрахувались: \(person.totalText)") { settling = person }
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.accentText)
                    } header: {
                        HStack {
                            Text(person.person)
                            Spacer()
                            Text(person.totalText).monospacedDigit()
                        }
                    }
                }
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(Theme.redText) }
            }
        }
        .overlay { if people == nil && errorMessage == nil { ProgressView() } }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Борги")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task { await load() }
        .refreshable { await load() }
        .confirmationDialog("Позначити, що ви розрахувались?", isPresented: Binding(
            get: { settling != nil }, set: { if !$0 { settling = nil } }), presenting: settling) { person in
            Button("Так, з \(person.person) розрахувались") {
                Task { await settle(person: person.person) }
            }
        }
    }

    private func load() async {
        do {
            people = try await api.debts().people
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func settle(person: String? = nil, debtId: Int? = nil) async {
        do {
            try await api.settleDebts(person: person, debtId: debtId)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension PersonDebtsDTO {
    var totalText: String {
        totals.sorted { $0.key < $1.key }.filter { $0.value != 0 }.map { currency, value in
            value > 0 ? "винні тобі \(Money.format(value, currency))" : "ти винен \(Money.format(-value, currency))"
        }.joined(separator: " · ")
    }
}

struct DebtRow: View {
    let debt: DebtDTO

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(debt.item).font(.system(size: 16)).foregroundStyle(Theme.ink)
                Text("\(debt.iOwe ? "ти маєш віддати" : "має віддати тобі") · \(ReportDates.dayMonth(debt.spentOn))")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink2)
            }
            Spacer()
            Text(Money.format(debt.amount, debt.currency))
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(debt.iOwe ? Theme.warn : Theme.ink)
        }
    }
}
