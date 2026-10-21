import SwiftUI

nonisolated struct ExpenseCategory: RawRepresentable, Hashable, Identifiable, Codable, CaseIterable {
    let rawValue: String

    init?(rawValue: String) {
        guard !rawValue.isEmpty else { return nil }
        self.rawValue = rawValue
    }

    private init(builtIn key: String) { rawValue = key }

    static let clothes = ExpenseCategory(builtIn: "clothes")
    static let groceries = ExpenseCategory(builtIn: "groceries")
    static let restaurants = ExpenseCategory(builtIn: "restaurants")
    static let transport = ExpenseCategory(builtIn: "transport")
    static let home = ExpenseCategory(builtIn: "home")
    static let health = ExpenseCategory(builtIn: "health")
    static let entertainment = ExpenseCategory(builtIn: "entertainment")
    static let other = ExpenseCategory(builtIn: "other")

    static let builtIns: [ExpenseCategory] = [.clothes, .groceries, .restaurants, .transport,
                                              .home, .health, .entertainment, .other]

    static var allCases: [ExpenseCategory] { builtIns + CustomCategories.all.map(\.category) }

    var id: String { rawValue }
    var isCustom: Bool { !Self.builtIns.contains(self) }
    private var custom: CategoryDTO? { CustomCategories.all.first { $0.key == rawValue } }

    var title: String {
        switch self {
        case .clothes:       "Одяг"
        case .groceries:     "Продукти"
        case .restaurants:   "Ресторани"
        case .transport:     "Транспорт"
        case .home:          "Дім"
        case .health:        "Здоров'я"
        case .entertainment: "Розваги"
        case .other:         "Інше"
        default:             custom?.title ?? "Інша категорія"
        }
    }

    var symbol: String { CategoryStyle.symbol(for: self) ?? defaultSymbol }
    var color: Color { Color(hex: CategoryStyle.colorHex(for: self) ?? defaultColorHex) }

    static var ordered: [ExpenseCategory] { CategoryStyle.order }

    var defaultSymbol: String {
        switch self {
        case .clothes:       "tshirt.fill"
        case .groceries:     "cart.fill"
        case .restaurants:   "fork.knife"
        case .transport:     "car.fill"
        case .home:          "house.fill"
        case .health:        "cross.case.fill"
        case .entertainment: "gamecontroller.fill"
        case .other:         "ellipsis"
        default:             custom?.symbol ?? "tag.fill"
        }
    }

    var defaultColorHex: UInt32 {
        switch self {
        case .clothes:       0xD44996
        case .groceries:     0x20A04E
        case .restaurants:   0xE57600
        case .transport:     0x0092D2
        case .home:          0x009B95
        case .health:        0xDE3B3D
        case .entertainment: 0x8658E1
        case .other:         0x79818D
        default:             custom.map { UInt32($0.color) } ?? 0x79818D
        }
    }
}

nonisolated enum CustomCategories {
    private static let key = "customCategories"

    static var all: [CategoryDTO] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([CategoryDTO].self, from: data)) ?? []
    }

    static func save(_ categories: [CategoryDTO]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(categories), forKey: key)
    }

    @discardableResult
    static func refresh(api: APIClient = APIClient()) async -> Bool {
        guard let fresh = try? await api.categories(), fresh != all else { return false }
        save(fresh)
        return true
    }
}

nonisolated enum CategoryStyle {
    private static let orderKey = "categoryOrder"
    private static func symbolKey(_ c: ExpenseCategory) -> String { "category.symbol.\(c.rawValue)" }
    private static func colorKey(_ c: ExpenseCategory) -> String { "category.color.\(c.rawValue)" }

    static let palette: [UInt32] = [0xD44996, 0xE5484D, 0xE57600, 0xD9A400, 0x20A04E, 0x009B95,
                                    0x0092D2, 0x2F5BFF, 0x8658E1, 0xB0569E, 0x8D6E4F, 0x79818D]
    static let symbols = ["tag.fill", "smoke.fill", "tshirt.fill", "shoe.fill", "cart.fill", "basket.fill", "fork.knife", "cup.and.saucer.fill",
                          "wineglass.fill", "car.fill", "bus.fill", "airplane", "fuelpump.fill", "house.fill",
                          "bolt.fill", "cross.case.fill", "pills.fill", "heart.fill", "gamecontroller.fill",
                          "film.fill", "music.note", "book.fill", "gift.fill", "pawprint.fill", "figure.run", "ellipsis"]

    static func symbol(for category: ExpenseCategory) -> String? {
        UserDefaults.standard.string(forKey: symbolKey(category))
    }

    static func colorHex(for category: ExpenseCategory) -> UInt32? {
        (UserDefaults.standard.object(forKey: colorKey(category)) as? Int).map { UInt32($0) }
    }

    static func set(symbol: String?, colorHex: UInt32?, for category: ExpenseCategory) {
        let defaults = UserDefaults.standard
        defaults.set(symbol, forKey: symbolKey(category))
        defaults.set(colorHex.map { Int($0) }, forKey: colorKey(category))
    }

    static var order: [ExpenseCategory] {
        let all = ExpenseCategory.allCases
        let saved = (UserDefaults.standard.stringArray(forKey: orderKey) ?? [])
            .compactMap(ExpenseCategory.init(rawValue:))
            .filter { all.contains($0) }
        return saved + all.filter { !saved.contains($0) }
    }

    static func setOrder(_ categories: [ExpenseCategory]) {
        UserDefaults.standard.set(categories.map(\.rawValue), forKey: orderKey)
    }
}

struct CategoryIcon: View {
    let category: ExpenseCategory
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: category.symbol)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(category.color)
            .frame(width: size, height: size)
            .background(category.color.opacity(0.16),
                        in: RoundedRectangle(cornerRadius: size * 0.33, style: .continuous))
    }
}
