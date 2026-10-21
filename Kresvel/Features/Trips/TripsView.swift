import SwiftUI

struct TripsView: View {
    @State private var trips: [TripDTO]?
    @State private var errorMessage: String?
    @State private var isAdding = false
    private let api = APIClient()

    var body: some View {
        List {
            if let trips {
                ForEach(trips) { trip in
                    NavigationLink { TripDetailView(trip: trip) } label: { TripRow(trip: trip) }
                }
                .onDelete { offsets in
                    guard let index = offsets.first else { return }
                    Task { await delete(trips[index]) }
                }
            }
            Section {
                Button { isAdding = true } label: {
                    Label("Нова поїздка", systemImage: "plus.circle.fill").foregroundStyle(Theme.accentText)
                }
            } footer: {
                Text(errorMessage ?? "Витрати в дні поїздки потраплять у неї самі, навіть записані раніше. Видалиш поїздку — витрати лишаться.")
                    .foregroundStyle(errorMessage == nil ? Theme.ink2 : Theme.redText)
            }
        }
        .overlay { if trips == nil && errorMessage == nil { ProgressView() } }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Подорожі")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $isAdding) {
            NewTripSheet { created in trips = [created] + (trips ?? []) }
                .presentationDetents([.large])
        }
    }

    private func load() async {
        do {
            trips = try await api.trips()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ trip: TripDTO) async {
        do {
            try await api.deleteTrip(id: trip.id)
            trips?.removeAll { $0.id == trip.id }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct TripRow: View {
    let trip: TripDTO

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: trip.isActive ? "airplane.departure" : "airplane")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(trip.isActive ? .white : Theme.accentText)
                .frame(width: 38, height: 38)
                .background(trip.isActive ? Theme.accent : Theme.accentSoft, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(trip.title).font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.ink)
                Text(TripText.dates(trip)).font(.system(size: 13)).foregroundStyle(Theme.ink2)
            }
            Spacer()
            Text(Money.format(trip.totalBase, trip.baseCurrency))
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
        }
    }
}

enum TripText {
    static func dates(_ trip: TripDTO) -> String {
        if let day = trip.dayNumber {
            return "день \(day) з \(trip.days) · \(trip.currency)"
        }
        return "\(ReportDates.dayMonth(trip.startOn)) – \(ReportDates.dayMonth(trip.endOn)) · \(trip.days) \(Plural.days(trip.days))"
    }
}

struct NewTripSheet: View {
    var onCreated: (TripDTO) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var currency = "CZK"
    @State private var start = Date.now
    @State private var end = Calendar.current.date(byAdding: .day, value: 3, to: .now) ?? .now
    @State private var isSaving = false
    @State private var errorMessage: String?
    private let api = APIClient()

    private var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Куди: «Прага», «Краків»", text: $title)
                    Picker("Валюта країни", selection: $currency) {
                        ForEach(BaseCurrency.all, id: \.self) { code in
                            Text("\(BaseCurrency.titles[code] ?? code) · \(code)").tag(code)
                        }
                    }
                } footer: {
                    Text("Поки поїздка триває, агент вважатиме суми без валюти саме цією валютою.")
                }
                Section {
                    DatePicker("Початок", selection: $start, displayedComponents: .date)
                    DatePicker("Кінець", selection: $end, in: start..., displayedComponents: .date)
                }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(Theme.redText) }
                }
            }
            .navigationTitle("Нова поїздка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Створити") { Task { await create() } }
                            .disabled(cleanTitle.isEmpty || cleanTitle.count > 40)
                    }
                }
            }
            .onChange(of: start) { _, newStart in if end < newStart { end = newStart } }
        }
    }

    private func create() async {
        isSaving = true
        defer { isSaving = false }
        do {
            let trip = try await api.addTrip(NewTripDTO(title: cleanTitle, currency: currency,
                                                        startOn: APIDates.day(start), endOn: APIDates.day(end)))
            onCreated(trip)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct TripDetailView: View {
    @State var trip: TripDTO
    @State private var expenses: [Expense] = []
    @State private var errorMessage: String?
    private let api = APIClient()

    private var maxCategory: Decimal { trip.byCategory.map(\.total).max() ?? 1 }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(TripText.dates(trip)).font(.system(size: 13)).foregroundStyle(Theme.ink2)
                    Text(Money.format(trip.totalBase, trip.baseCurrency))
                        .font(.system(size: 32, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink)
                    if trip.currency != trip.baseCurrency {
                        Text("≈ \(Money.format(trip.totalLocal, trip.currency)) у валюті країни")
                            .font(.system(size: 14)).foregroundStyle(Theme.ink2)
                    }
                    Text("\(Money.format(trip.perDayBase, trip.baseCurrency)) на день · \(trip.count) \(Plural.expenses(trip.count))")
                        .font(.system(size: 14)).foregroundStyle(Theme.ink2)
                }
                .padding(.vertical, 4)
            }

            if !trip.byCategory.isEmpty {
                Section("За категоріями") {
                    ForEach(trip.byCategory, id: \.category) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Label(item.category.title, systemImage: item.category.symbol)
                                    .foregroundStyle(Theme.ink)
                                Spacer()
                                Text(Money.format(item.total, trip.baseCurrency)).monospacedDigit().foregroundStyle(Theme.ink)
                            }
                            .font(.system(size: 15))
                            GeometryReader { geo in
                                Capsule().fill(item.category.color)
                                    .frame(width: max(geo.size.width * share(item.total), 4))
                            }
                            .frame(height: 6)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            Section {
                ForEach(expenses) { expense in
                    ExpenseRow(expense: expense)
                        .listRowInsets(EdgeInsets())
                        .swipeActions {
                            Button("Не з поїздки") { Task { await remove(expense) } }.tint(Theme.warn)
                        }
                }
            } header: {
                Text("Витрати")
            } footer: {
                Text(errorMessage ?? "Свайп вліво — «Не з поїздки»: напр. підписка, що списалась удома.")
                    .foregroundStyle(errorMessage == nil ? Theme.ink2 : Theme.redText)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle(trip.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task { await load() }
        .refreshable { await load() }
    }

    private func share(_ value: Decimal) -> Double {
        guard maxCategory > 0 else { return 0 }
        return Double(truncating: (value / maxCategory) as NSDecimalNumber)
    }

    private func load() async {
        do {
            async let list = api.tripExpenses(id: trip.id)
            async let all = api.trips()
            expenses = try await list
            let fresh = try await all
            if let updated = fresh.first(where: { $0.id == trip.id }) { trip = updated }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func remove(_ expense: Expense) async {
        do {
            try await api.removeFromTrip(tripId: trip.id, expenseId: expense.id)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct TripBanner: View {
    let trip: TripDTO
    var onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Image(systemName: "airplane.departure")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Theme.accent, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(trip.title) · день \(trip.dayNumber ?? 1) з \(trip.days)")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text("Суми без валюти — у \(trip.currency)")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.ink2)
                }
                Spacer()
                Text(Money.format(trip.totalBase, trip.baseCurrency))
                    .font(.system(size: 16, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink3)
            }
            .padding(14)
            .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
