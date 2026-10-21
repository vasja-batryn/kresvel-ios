import Foundation
import Network
import Observation
import SwiftData
import SwiftUI

@Model
final class PendingExpense {
    @Attribute(.unique) var clientId: String
    var item: String
    var amount: Decimal
    var quantity: Int
    var currency: String
    var category: String
    var merchant: String?
    var spentOn: Date
    var bankEur: Decimal?
    var createdAt: Date
    var serverId: Int?
    var lastError: String?

    init(draft: NewExpenseDTO, spentOn: Date, bankEur: Decimal?) {
        clientId = UUID().uuidString
        item = draft.item
        amount = draft.amount
        quantity = draft.quantity
        currency = draft.currency
        category = draft.category
        merchant = draft.merchant
        self.spentOn = spentOn
        self.bankEur = bankEur
        createdAt = .now
    }

    var draft: NewExpenseDTO {
        NewExpenseDTO(item: item, amount: amount, quantity: quantity, currency: currency, category: category,
                      merchant: merchant, spentOn: APIDates.day(spentOn))
    }
}

struct QueuedExpense: Identifiable {
    let id: String
    let item: String
    let amount: Decimal
    let currency: String
    let spentOn: Date
    let error: String?
}

@Observable
final class OfflineQueue {
    static let shared = OfflineQueue()

    private(set) var items: [QueuedExpense] = []
    private(set) var isSending = false
    var onSent: () -> Void = {}

    @ObservationIgnored private let context: ModelContext?
    @ObservationIgnored private let monitor = NWPathMonitor()
    @ObservationIgnored private var isMonitoring = false

    private init() {
        let url = URL.applicationSupportDirectory.appending(path: "offline-queue.store")
        let container = try? ModelContainer(for: PendingExpense.self, configurations: ModelConfiguration(url: url))
        context = container.map { ModelContext($0) }
        refresh()
    }

    func startMonitoring() {
        guard !isMonitoring else { return }
        isMonitoring = true
        monitor.pathUpdateHandler = { path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in await OfflineQueue.shared.flush() }
        }
        monitor.start(queue: DispatchQueue(label: "offline-queue.network"))
    }

    func enqueue(_ draft: NewExpenseDTO, spentOn: Date, bankEur: Decimal?) {
        guard let context else { return }
        context.insert(PendingExpense(draft: draft, spentOn: spentOn, bankEur: bankEur))
        try? context.save()
        refresh()
    }

    func remove(id: String) {
        guard let context, let item = fetch().first(where: { $0.clientId == id }) else { return }
        context.delete(item)
        try? context.save()
        refresh()
    }

    func flush() async {
        guard !isSending, let context, !items.isEmpty else { return }
        isSending = true
        defer { isSending = false; refresh() }
        let api = APIClient()
        var sentAny = false
        for item in fetch() {
            do {
                var id = item.serverId
                if id == nil {
                    let saved = try await api.createExpense(item.draft, idempotencyKey: item.clientId)
                    id = saved.id
                    item.serverId = saved.id
                    try? context.save()
                    ExpenseStore.shared.upsert([saved])
                }
                if let bank = item.bankEur, let id {
                    ExpenseStore.shared.upsert([try await api.updateExpense(id: id, ExpensePatchDTO(amountEur: bank))])
                }
                context.delete(item)
                try? context.save()
                sentAny = true
            } catch where error.isOffline {
                break
            } catch {
                item.lastError = error.localizedDescription
                try? context.save()
            }
        }
        if sentAny { onSent() }
    }

    private func fetch() -> [PendingExpense] {
        guard let context else { return [] }
        let order = FetchDescriptor<PendingExpense>(sortBy: [SortDescriptor(\.createdAt)])
        return (try? context.fetch(order)) ?? []
    }

    private func refresh() {
        items = fetch().map { QueuedExpense(id: $0.clientId, item: $0.item, amount: $0.amount, currency: $0.currency,
                                            spentOn: $0.spentOn, error: $0.lastError) }
    }
}

struct PendingQueueBanner: View {
    let queue: OfflineQueue
    @State private var isListOpen = false

    var body: some View {
        Button { isListOpen = true } label: {
            HStack(spacing: 12) {
                Image(systemName: queue.items.contains { $0.error != nil } ? "exclamationmark.icloud" : "icloud.and.arrow.up")
                    .font(.system(size: 18)).foregroundStyle(Theme.warn)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(queue.items.count) \(Plural.expenses(queue.items.count)) чекають на сервер")
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
                    Text("Ще не в сумах. Відлетять самі, щойно буде зв'язок.")
                        .font(.system(size: 12)).foregroundStyle(Theme.ink2)
                }
                Spacer()
                if queue.isSending { ProgressView() }
            }
            .padding(14)
            .background(Theme.warnSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $isListOpen) {
            NavigationStack { PendingQueueList(queue: queue) }
                .presentationDetents([.medium, .large])
        }
    }
}

struct PendingQueueList: View {
    let queue: OfflineQueue
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            ForEach(queue.items) { item in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(item.item).foregroundStyle(Theme.ink)
                        Spacer()
                        Text(Money.format(item.amount, item.currency)).monospacedDigit().foregroundStyle(Theme.ink)
                    }
                    if let error = item.error {
                        Text(error).font(.system(size: 12)).foregroundStyle(Theme.redText)
                    }
                }
                .swipeActions {
                    Button("Видалити", role: .destructive) { queue.remove(id: item.id) }
                }
            }
        }
        .navigationTitle("Чекають відправки")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Готово") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Надіслати") { Task { await queue.flush() } }.disabled(queue.isSending)
            }
        }
        .onChange(of: queue.items.isEmpty) { _, empty in if empty { dismiss() } }
    }
}
