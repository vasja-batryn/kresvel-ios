import Foundation

nonisolated struct Expense: Identifiable, Hashable, Codable {
    let id: Int
    var item: String
    var amount: Decimal
    var quantity: Int
    var currency: String
    var category: ExpenseCategory
    var merchant: String?
    var spentOn: Date
    var rawText: String?
    var amountEur: Decimal?
    var fxRate: Decimal?
    var amountBase: Decimal?
    var createdAt: Date?
    var receiptId: Int?

    init(id: Int, item: String, amount: Decimal, quantity: Int = 1, currency: String,
         category: ExpenseCategory, merchant: String?, spentOn: Date, rawText: String? = nil,
         amountEur: Decimal?, fxRate: Decimal? = nil, amountBase: Decimal? = nil,
         createdAt: Date? = nil, receiptId: Int? = nil) {
        self.id = id
        self.item = item
        self.amount = amount
        self.quantity = quantity
        self.currency = currency
        self.category = category
        self.merchant = merchant
        self.spentOn = spentOn
        self.rawText = rawText
        self.amountEur = amountEur
        self.fxRate = fxRate
        self.amountBase = amountBase
        self.createdAt = createdAt
        self.receiptId = receiptId
    }

    var baseAmount: Decimal? {
        let base = BaseCurrency.code
        if base == "EUR" { return amountEur }
        if currency == base { return amount }
        return amountBase
    }
}

struct CategoryTotal: Identifiable, Hashable {
    let category: ExpenseCategory
    let total: Double
    var id: ExpenseCategory { category }
}

enum Money {
    static let symbols = BaseCurrency.symbols

    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "uk_UA")
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return f
    }()

    static let mask = "•••"

    static var isHidden: Bool { UserDefaults.standard.bool(forKey: SettingsKey.hideAmounts) }

    static func format(_ value: Decimal, _ currency: String = BaseCurrency.code) -> String {
        isHidden ? "\(mask) \(symbols[currency] ?? currency)" : plain(value, currency)
    }

    static func plain(_ value: Decimal, _ currency: String = BaseCurrency.code) -> String {
        let number = formatter.string(from: value as NSDecimalNumber) ?? "\(value)"
        return "\(number) \(symbols[currency] ?? currency)"
    }

    static func format(_ value: Double, _ currency: String = BaseCurrency.code) -> String {
        format(Decimal(value), currency)
    }

    static func split(_ value: Decimal) -> (whole: String, cents: String) {
        if isHidden { return (mask, "") }
        let text = formatter.string(from: value as NSDecimalNumber) ?? "\(value)"
        guard let comma = text.lastIndex(of: ",") else { return (text, "") }
        return (String(text[..<comma]), String(text[comma...]))
    }
}

enum DayText {
    private static let months = ["січ", "лют", "бер", "кві", "тра", "чер",
                                 "лип", "сер", "вер", "жов", "лис", "гру"]

    static func short(_ date: Date, calendar: Calendar = .current) -> String {
        if calendar.isDateInToday(date) { return "сьогодні" }
        if calendar.isDateInYesterday(date) { return "вчора" }
        let c = calendar.dateComponents([.day, .month], from: date)
        return "\(c.day ?? 0) \(months[(c.month ?? 1) - 1])"
    }
}
