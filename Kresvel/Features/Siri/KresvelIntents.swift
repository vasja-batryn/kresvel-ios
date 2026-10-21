import AppIntents

struct AddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Додати витрату"
    static let description = IntentDescription("Опиши покупку своїми словами — агент розбере її, а збереже після підтвердження.")

    @Parameter(title: "Що купив", requestValueDialog: "Що купив і за скільки?")
    var text: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let api = APIClient()
        let response = try await api.chat(text, conversationId: nil)
        guard let action = response.pendingActions.first,
              case .save(let preview) = action.preview, !preview.expenses.isEmpty else {
            return .result(dialog: IntentDialog(stringLiteral: response.reply))
        }
        let summary = preview.expenses
            .map { "\($0.item) \(Money.format($0.amount, $0.currency))" }
            .joined(separator: ", ")
        try await requestConfirmation(result: .result(dialog: IntentDialog(stringLiteral: "Зберегти: \(summary)?")),
                                      confirmationActionName: .add)
        try await api.confirm(actionId: action.actionId, conversationId: response.conversationId)
        return .result(dialog: IntentDialog(stringLiteral: "Записав: \(summary)"))
    }
}

struct MonthTotalIntent: AppIntent {
    static let title: LocalizedStringResource = "Скільки витрачено цього місяця"
    static let description = IntentDescription("Сума витрат з 1-го числа в основній валюті.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let start = HomeViewModel.monthStart(of: .now)
        let page = try await APIClient().expensePage(from: start, to: .now, categories: [], currency: nil,
                                                     search: "", offset: 0, limit: 1)
        let text = "Цього місяця — \(Money.format(page.total)), \(page.totalCount) \(Plural.expenses(page.totalCount))."
        return .result(dialog: IntentDialog(stringLiteral: text))
    }
}

struct KresvelShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddExpenseIntent(),
                    phrases: ["Додай витрату в \(.applicationName)",
                              "Add expense in \(.applicationName)",
                              "Log a purchase in \(.applicationName)"],
                    shortTitle: "Додати витрату",
                    systemImageName: "plus.circle.fill")
        AppShortcut(intent: MonthTotalIntent(),
                    phrases: ["Скільки я витратив у \(.applicationName)",
                              "How much did I spend in \(.applicationName)"],
                    shortTitle: "Витрати за місяць",
                    systemImageName: "chart.bar.fill")
    }
}
