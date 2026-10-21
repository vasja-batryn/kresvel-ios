import SwiftUI

struct SubscriptionsView: View {
    @State private var data: SubscriptionsDTO?
    @State private var errorMessage: String?
    @State private var busyKeys: Set<String> = []
    private let api = APIClient()

    var body: some View {
        List {
            if let data {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("На місяць").font(.system(size: 13)).foregroundStyle(Theme.ink2)
                        Text(Money.format(data.monthlyTotal, data.currency))
                            .font(.system(size: 30, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink)
                        Text(yearText(data))
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.ink2)
                    }
                    .padding(.vertical, 4)
                }

                if !data.active.isEmpty {
                    Section("Мої підписки") {
                        ForEach(data.active, id: \.listID) { SubscriptionRow(subscription: $0) }
                            .onDelete { offsets in
                                guard let index = offsets.first else { return }
                                Task { await delete(data.active[index]) }
                            }
                    }
                }

                if !data.suggested.isEmpty {
                    Section {
                        ForEach(data.suggested, id: \.listID) { suggestion in
                            VStack(alignment: .leading, spacing: 10) {
                                SubscriptionRow(subscription: suggestion)
                                HStack(spacing: 10) {
                                    Button("Додати") { Task { await save(suggestion, status: "active") } }
                                        .buttonStyle(.borderedProminent)
                                    Button("Це не підписка") { Task { await save(suggestion, status: "dismissed") } }
                                        .buttonStyle(.bordered)
                                }
                                .font(.system(size: 14, weight: .semibold))
                                .disabled(busyKeys.contains(suggestion.key))
                            }
                            .padding(.vertical, 4)
                        }
                    } header: {
                        Text("Схоже на підписку")
                    } footer: {
                        Text("Знайдено в історії: однакова назва, схожа сума і рівні проміжки між покупками.")
                    }
                }

                if data.active.isEmpty && data.suggested.isEmpty {
                    Section {
                        Text("Поки нічого регулярного. Коли той самий платіж повториться тричі, він з'явиться тут.")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.ink2)
                    }
                }
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(Theme.redText) }
            }
        }
        .overlay { if data == nil && errorMessage == nil { ProgressView() } }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Підписки")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task { await load() }
        .refreshable { await load() }
    }

    private func yearText(_ data: SubscriptionsDTO) -> String {
        let count = data.active.count
        guard count > 0 else { return "Додай підписки, щоб бачити, скільки вони коштують" }
        return "\(Money.format(data.monthlyTotal * 12, data.currency)) на рік · \(count) \(Plural.subscriptions(count))"
    }

    private func load() async {
        do {
            let loaded = try await api.subscriptions()
            data = loaded
            errorMessage = nil
            await SubscriptionReminder.reschedule(loaded.active)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save(_ suggestion: SubscriptionDTO, status: String) async {
        busyKeys.insert(suggestion.key)
        defer { busyKeys.remove(suggestion.key) }
        do {
            try await api.saveSubscription(suggestion.input(status: status))
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ subscription: SubscriptionDTO) async {
        guard let id = subscription.id else { return }
        do {
            try await api.deleteSubscription(id: id)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct SubscriptionRow: View {
    let subscription: SubscriptionDTO

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: subscription.category, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(subscription.title).font(.system(size: 16)).foregroundStyle(Theme.ink)
                Text("\(subscription.period.title) · \(nextText)")
                    .font(.system(size: 13))
                    .foregroundStyle(subscription.daysLeft <= 1 ? Theme.warn : Theme.ink2)
            }
            Spacer()
            Text(Money.format(subscription.amount, subscription.currency))
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
        }
    }

    private var nextText: String {
        switch subscription.daysLeft {
        case 0: "спишеться сьогодні"
        case 1: "спишеться завтра"
        default: "наступне \(ReportDates.dayMonth(subscription.nextDate))"
        }
    }
}

extension Plural {
    static func subscriptions(_ n: Int) -> String {
        let mod10 = n % 10, mod100 = n % 100
        if mod10 == 1 && mod100 != 11 { return "підписка" }
        if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "підписки" }
        return "підписок"
    }
}
