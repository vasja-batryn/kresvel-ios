import Foundation

enum MockData {
    private static func daysAgo(_ n: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: -n, to: .now) ?? .now
    }

    static let recent: [Expense] = [
        Expense(id: 1, item: "Джинси", amount: 39.99, currency: "EUR", category: .clothes,
                merchant: "NewYorker", spentOn: daysAgo(1), amountEur: 39.99),
        Expense(id: 2, item: "Футболка", amount: 12.00, currency: "EUR", category: .clothes,
                merchant: "NewYorker", spentOn: daysAgo(1), amountEur: 12.00),
        Expense(id: 3, item: "Продукти", amount: 486.30, currency: "CZK", category: .groceries,
                merchant: "Billa", spentOn: daysAgo(2), amountEur: 19.42),
        Expense(id: 4, item: "Поїздка", amount: 214.00, currency: "CZK", category: .transport,
                merchant: "Bolt", spentOn: daysAgo(2), amountEur: 8.55),
        Expense(id: 5, item: "Ліки", amount: 386.00, currency: "UAH", category: .health,
                merchant: "Аптека АНЦ", spentOn: daysAgo(4), amountEur: 7.97),
    ]

    static let monthByCategory: [CategoryTotal] = [
        CategoryTotal(category: .groceries, total: 412.30),
        CategoryTotal(category: .restaurants, total: 236.80),
        CategoryTotal(category: .home, total: 198.00),
        CategoryTotal(category: .transport, total: 142.40),
        CategoryTotal(category: .clothes, total: 131.99),
        CategoryTotal(category: .entertainment, total: 74.50),
        CategoryTotal(category: .health, total: 58.90),
        CategoryTotal(category: .other, total: 29.71),
    ]

    static var monthTotal: Double { monthByCategory.reduce(0) { $0 + $1.total } }
    static let monthName = "жовтні"
    static let previousMonthName = "вересні"
    static let changePercent = -6
    static let entriesCount = 27
}
