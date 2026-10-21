import Foundation
import WidgetKit

nonisolated struct WidgetSnapshot: Codable {
    static let appGroup = "group.com.kresvel.finance"
    static let key = "widgetSnapshot"

    struct Budget: Codable {
        let title: String
        let percent: Int
        let level: String
        let colorHex: UInt32
    }

    let monthTotal: Decimal
    let currency: String
    let monthName: String
    let budgets: [Budget]
    let updatedAt: Date
    var hidden: Bool? = nil

    @MainActor static func save(summary: HomeSummary, budgets: [BudgetDTO]) {
        guard let defaults = UserDefaults(suiteName: appGroup) else { return }
        let top = budgets.sorted { $0.percent > $1.percent }.prefix(3).map {
            Budget(title: $0.category.title, percent: $0.percent, level: $0.level.rawValue,
                   colorHex: CategoryStyle.colorHex(for: $0.category) ?? $0.category.defaultColorHex)
        }
        let snapshot = WidgetSnapshot(monthTotal: summary.monthTotal, currency: BaseCurrency.symbol,
                                      monthName: summary.monthName, budgets: Array(top), updatedAt: .now,
                                      hidden: Money.isHidden)
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
