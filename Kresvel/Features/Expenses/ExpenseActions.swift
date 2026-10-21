import SwiftUI

enum ExpenseActions {
    static func repeatDraft(_ expense: Expense, on day: Date = .now) -> NewExpenseDTO {
        NewExpenseDTO(item: expense.item, amount: expense.amount, quantity: expense.quantity,
                      currency: expense.currency, category: expense.category.rawValue,
                      merchant: expense.merchant, spentOn: APIDates.day(day))
    }

    static func repeatToday(_ expense: Expense, api: APIClient = APIClient()) async -> Bool {
        let draft = repeatDraft(expense)
        do {
            _ = try await api.createExpense(draft)
            return true
        } catch where error.isOffline {
            OfflineQueue.shared.enqueue(draft, spentOn: .now, bankEur: nil)
            return true
        } catch {
            return false
        }
    }

    static func question(about expense: Expense) -> String {
        if let merchant = expense.merchant, !merchant.isEmpty {
            return "Скільки я витратив у \(merchant) цього місяця?"
        }
        return "Як часто я купую «\(expense.item)» і скільки це виходить на місяць?"
    }
}

extension View {
    func expenseContextMenu(_ expense: Expense,
                            onOpen: @escaping () -> Void,
                            onRepeat: @escaping () -> Void,
                            onAsk: @escaping () -> Void,
                            onDelete: (() -> Void)? = nil) -> some View {
        contextMenu {
            Button(action: onOpen) { Label("Відкрити", systemImage: "doc.text.magnifyingglass") }
            Button(action: onRepeat) { Label("Ще раз сьогодні", systemImage: "arrow.clockwise") }
            Button(action: onAsk) { Label("Спитати агента", systemImage: "bubble.left") }
            if let onDelete {
                Divider()
                Button(role: .destructive, action: onDelete) { Label("Видалити", systemImage: "trash") }
            }
        }
    }
}
