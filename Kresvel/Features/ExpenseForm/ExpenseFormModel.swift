import Foundation
import Observation

@Observable
final class ExpenseFormModel {
    enum Mode {
        case create
        case edit(Expense)
    }

    let mode: Mode

    var amountText = ""
    var currency = "EUR"
    var item = ""
    var category: ExpenseCategory = .groceries
    var merchant = ""
    var spentOn = Date()
    var quantity = 1
    var bankText = ""

    private(set) var isSaving = false
    var errorMessage: String?

    @ObservationIgnored private let api: APIClient?
    @ObservationIgnored private let initialBankText: String

    init(mode: Mode, api: APIClient?) {
        self.mode = mode
        self.api = api
        var original: Expense?
        if case .edit(let e) = mode { original = e }
        initialBankText = original?.amountEur.map { DecimalInput.text($0) } ?? ""

        if let e = original {
            amountText = DecimalInput.text(e.amount)
            currency = e.currency
            item = e.item
            category = e.category
            merchant = e.merchant ?? ""
            spentOn = e.spentOn
            quantity = e.quantity
            bankText = initialBankText
        }
    }

    var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    var title: String { isEditing ? "Редагувати" : "Нова витрата" }
    var saveTitle: String { isEditing ? "Зберегти зміни" : "Зберегти" }

    var bankPlaceholder: String {
        currency == "EUR" ? (amountText.isEmpty ? "0,00" : amountText) : "за курсом НБУ"
    }

    var amount: Decimal? { DecimalInput.parse(amountText) }

    var amountError: String? {
        guard !amountText.isEmpty else { return nil }
        guard let amount else { return "Не схоже на суму" }
        return amount > 0 ? nil : "Вкажи суму більшу за 0"
    }

    var bankError: String? {
        guard !bankText.isEmpty else { return nil }
        guard let value = DecimalInput.parse(bankText), value > 0 else { return "Вкажи суму більшу за 0 або залиш порожнім" }
        return nil
    }

    var isValid: Bool {
        (amount ?? 0) > 0 && bankError == nil
            && !item.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private(set) var wasQueued = false

    func save() async -> Expense? {
        guard isValid, let amount, !isSaving else { return nil }
        isSaving = true
        defer { isSaving = false }
        errorMessage = nil

        let cleanItem = item.trimmingCharacters(in: .whitespaces)
        let cleanMerchant = merchant.trimmingCharacters(in: .whitespaces)
        let bank = bankText.isEmpty ? nil : DecimalInput.parse(bankText)

        do {
            switch mode {
            case .create:
                let draft = NewExpenseDTO(item: cleanItem, amount: amount, quantity: quantity,
                                          currency: currency, category: category.rawValue,
                                          merchant: cleanMerchant.isEmpty ? nil : cleanMerchant,
                                          spentOn: APIDates.day(spentOn))
                guard let api else { return demoExpense(id: Int.random(in: 1000...9999), amount: amount, bank: bank) }
                var saved = try await api.createExpense(draft)
                if let bank {
                    saved = try await api.updateExpense(id: saved.id, ExpensePatchDTO(amountEur: bank))
                }
                return saved

            case .edit(let original):
                let patch = makePatch(original: original, item: cleanItem, amount: amount,
                                      merchant: cleanMerchant, bank: bank)
                if patch.isEmpty { return original }
                guard let api else { return demoExpense(id: original.id, amount: amount, bank: bank) }
                return try await api.updateExpense(id: original.id, patch)
            }
        } catch where error.isOffline && !isEditing {
            OfflineQueue.shared.enqueue(NewExpenseDTO(item: cleanItem, amount: amount, quantity: quantity,
                                                      currency: currency, category: category.rawValue,
                                                      merchant: cleanMerchant.isEmpty ? nil : cleanMerchant,
                                                      spentOn: APIDates.day(spentOn)),
                                        spentOn: spentOn, bankEur: bank)
            wasQueued = true
            return nil
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    private func makePatch(original o: Expense, item: String, amount: Decimal,
                           merchant: String, bank: Decimal?) -> ExpensePatchDTO {
        var patch = ExpensePatchDTO()
        if item != o.item { patch.item = item }
        if amount != o.amount { patch.amount = amount }
        if quantity != o.quantity { patch.quantity = quantity }
        if currency != o.currency { patch.currency = currency }
        if category != o.category { patch.category = category.rawValue }
        if !merchant.isEmpty && merchant != o.merchant { patch.merchant = merchant }
        if !Calendar.current.isDate(spentOn, inSameDayAs: o.spentOn) { patch.spentOn = APIDates.day(spentOn) }
        if bankText != initialBankText, let bank { patch.amountEur = bank }
        return patch
    }

    private func demoExpense(id: Int, amount: Decimal, bank: Decimal?) -> Expense {
        Expense(id: id, item: item, amount: amount, quantity: quantity, currency: currency,
                category: category, merchant: merchant.isEmpty ? nil : merchant, spentOn: spentOn,
                rawText: "форма в застосунку", amountEur: bank ?? (currency == "EUR" ? amount : nil))
    }
}

enum DecimalInput {
    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "uk_UA")
        f.numberStyle = .decimal
        f.usesGroupingSeparator = false
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return f
    }()

    static func text(_ value: Decimal) -> String {
        formatter.string(from: value as NSDecimalNumber) ?? "\(value)"
    }

    static func parse(_ text: String) -> Decimal? {
        let cleaned = text
            .replacingOccurrences(of: ",", with: ".")
            .filter { !$0.isWhitespace }
        let parts = cleaned.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count),
              parts.allSatisfy({ $0.allSatisfy { "0123456789".contains($0) } }),
              !(parts.first?.isEmpty ?? true) || !(parts.last?.isEmpty ?? true),
              parts.count == 1 || parts[1].count <= 2
        else { return nil }
        return Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX"))
    }
}
