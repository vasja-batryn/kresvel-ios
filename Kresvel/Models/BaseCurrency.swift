import Foundation

nonisolated enum BaseCurrency {
    static let all = ["EUR", "UAH", "CZK", "PLN", "USD", "GBP"]
    static let symbols = ["EUR": "€", "UAH": "₴", "USD": "$", "PLN": "zł", "GBP": "£", "CZK": "Kč"]
    static let titles = ["EUR": "Євро", "UAH": "Гривня", "CZK": "Чеська крона",
                         "PLN": "Польський злотий", "USD": "Долар США", "GBP": "Фунт стерлінгів"]

    private static let key = "baseCurrency"

    static var code: String {
        UserDefaults.standard.string(forKey: key) ?? "EUR"
    }

    static var symbol: String { symbols[code] ?? code }

    static func save(_ code: String) {
        UserDefaults.standard.set(code, forKey: key)
    }

    @discardableResult
    static func refresh(api: APIClient = APIClient()) async -> Bool {
        guard let settings = try? await api.settings(), settings.baseCurrency != code else { return false }
        save(settings.baseCurrency)
        return true
    }
}
