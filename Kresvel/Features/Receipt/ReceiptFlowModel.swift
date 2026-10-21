import Foundation
import Observation
import UIKit

struct ReceiptItem: Identifiable, Hashable {
    let id = UUID()
    var item: String
    var amount: Decimal
    var quantity: Int
    var currency: String
    var category: ExpenseCategory
    var merchant: String?
    var spentOn: Date
    var isSelected = true

    var dto: NewExpenseDTO {
        NewExpenseDTO(item: item, amount: amount, quantity: quantity, currency: currency,
                      category: category.rawValue, merchant: merchant, spentOn: APIDates.day(spentOn))
    }
}

@Observable
final class ReceiptFlowModel {
    enum Phase: Equatable {
        case reading
        case review
        case unreadable(String)
        case failed(String)
    }

    let input: ReceiptInput
    private(set) var phase: Phase = .reading
    private(set) var startedAt = Date.now

    var items: [ReceiptItem] = []
    private(set) var merchant: String?
    private(set) var receiptTotal: Decimal?
    private(set) var isSaving = false
    var saveError: String?

    @ObservationIgnored private let api: APIClient?
    @ObservationIgnored private var actionId: String?

    init(input: ReceiptInput, api: APIClient?) {
        self.input = input
        self.api = api
    }

    func start() async {
        phase = .reading
        startedAt = .now
        guard let api else {
            try? await Task.sleep(for: .seconds(2))
            apply(merchant: "Lidl", total: 22.38, items: Self.demoItems)
            return
        }
        do {
            let action = try await api.uploadReceipt(input.data, filename: input.filename, mimeType: input.mimeType)
            guard case .save(let preview) = action.preview else { throw APIError.badResponse }
            actionId = action.actionId
            apply(merchant: preview.merchant, total: preview.receiptTotal,
                  items: preview.expenses.map {
                      ReceiptItem(item: $0.item, amount: $0.amount, quantity: $0.quantity, currency: $0.currency,
                                  category: $0.category, merchant: $0.merchant, spentOn: $0.spentOn)
                  })
        } catch {
            if Task.isCancelled { return }
            if let apiError = error as? APIError, case .unreadable = apiError {
                phase = .unreadable("Текст розмитий, або на фото не чек. Ось що допоможе:")
            } else {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    private func apply(merchant: String?, total: Decimal?, items: [ReceiptItem]) {
        self.merchant = merchant
        self.receiptTotal = total
        self.items = items
        phase = .review
    }

    var currency: String { items.first?.currency ?? "EUR" }
    var selected: [ReceiptItem] { items.filter(\.isSelected) }
    var selectedTotal: Decimal { selected.reduce(0) { $0 + $1.amount } }
    var itemsTotal: Decimal { items.reduce(0) { $0 + $1.amount } }

    var mismatch: Decimal? {
        guard let receiptTotal else { return nil }
        let diff = receiptTotal - itemsTotal
        return abs(diff) < 0.01 ? nil : diff
    }

    var title: String { merchant.map { "Чек · \($0)" } ?? "Чек" }

    func toggle(_ item: ReceiptItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].isSelected.toggle()
    }

    func addMismatchLine() {
        guard let diff = mismatch, diff > 0 else { return }
        items.append(ReceiptItem(item: "Різниця з чеком", amount: diff, quantity: 1, currency: currency,
                                 category: .other, merchant: merchant, spentOn: items.first?.spentOn ?? .now))
    }

    func save() async -> Bool {
        guard !selected.isEmpty, !isSaving else { return false }
        guard let api, let actionId else { return true }
        isSaving = true
        defer { isSaving = false }
        do {
            try await api.confirm(actionId: actionId, conversationId: nil, expenses: selected.map(\.dto))
            return true
        } catch APIError.expired(_), APIError.notFound(_) {
            saveError = "Минуло більше 10 хвилин, і сервер забув цей чек. Надішли його ще раз."
        } catch {
            saveError = error.localizedDescription
        }
        return false
    }

    private static let demoItems: [ReceiptItem] = {
        let today = Date.now
        func item(_ name: String, _ amount: Decimal, _ qty: Int = 1, _ category: ExpenseCategory = .groceries) -> ReceiptItem {
            ReceiptItem(item: name, amount: amount, quantity: qty, currency: "EUR", category: category,
                        merchant: "Lidl", spentOn: today)
        }
        return [item("молоко", 1.29, 2), item("булочка", 0.36, 4), item("сир", 3.49), item("банани", 1.62),
                item("курка", 5.99), item("помідори", 2.18), item("кава", 4.99), item("пакет", 0.15, 1, .other),
                item("мило", 1.42, 1, .home)]
    }()
}

extension Plural {
    static func positions(_ n: Int) -> String {
        let mod10 = n % 10, mod100 = n % 100
        if mod10 == 1 && mod100 != 11 { return "позицію" }
        if (2...4).contains(mod10) && !(12...14).contains(mod100) { return "позиції" }
        return "позицій"
    }
}
