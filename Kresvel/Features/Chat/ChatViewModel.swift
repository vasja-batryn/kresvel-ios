import Foundation
import Observation

@Observable
final class ChatViewModel {
    var messages: [ChatMessage]
    var input = ""
    var thinkingSince: Date?
    private(set) var isOffline = false

    var isThinking: Bool { thinkingSince != nil }

    @ObservationIgnored private let api: APIClient?
    @ObservationIgnored private var conversationId: String?
    @ObservationIgnored private var sendTask: Task<Void, Never>?

    init(api: APIClient? = nil, messages: [ChatMessage] = []) {
        self.api = api
        self.messages = messages
    }

    static func live() -> ChatViewModel {
        ChatViewModel(api: APIClient(), messages: [
            ChatMessage(kind: .agent("Привіт! Напиши, що купив, або спитай про витрати 🙂")),
        ])
    }

    func startNewConversation() {
        stopThinking()
        conversationId = nil
        input = ""
        messages = [ChatMessage(kind: .agent("Нова розмова. Що купив або що порахувати? 🙂"))]
    }

    func showHelp() {
        messages.append(ChatMessage(kind: .agent("""
        Ось що я вмію:
        • записати покупки: «вчора в Billa продукти на 486 крон», «дві сорочки за 14 євро»;
        • порахувати: «скільки пішло на ресторани цього місяця?», «топ магазинів за тиждень»;
        • виправити: «Billa 18-го була 468, а не 486» або «видали Bolt за вчора»;
        • прочитати чек — кнопка 📷 ліворуч від поля;
        • записати голосом — 🎤, коли поле порожнє.
        Перед кожним записом чи зміною я питаю підтвердження.
        """)))
    }

    func loadExpense(id: Int) async -> Expense? {
        if let api, let expense = try? await api.expense(id: id) { return expense }
        return ExpenseStore.shared.expense(id: id)
    }

    func knownMerchants() async -> [String] {
        guard let api, let expenses = try? await api.expenses(limit: 500) else { return [] }
        return Array(Set(expenses.compactMap(\.merchant)))
    }

    func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isThinking else { return }
        input = ""
        let message = ChatMessage(kind: .user(text))
        messages.append(message)
        deliver(text, messageID: message.id)
    }

    func retry(_ messageID: UUID) {
        guard !isThinking, let index = messages.firstIndex(where: { $0.id == messageID }),
              case .user(let text, _) = messages[index].kind else { return }
        messages[index].kind = .user(text, failed: false)
        deliver(text, messageID: messageID)
    }

    func stopThinking() {
        sendTask?.cancel()
    }

    private func deliver(_ text: String, messageID: UUID) {
        thinkingSince = .now
        sendTask = Task {
            defer { thinkingSince = nil }
            guard let api else {
                try? await Task.sleep(for: .seconds(1.5))
                messages.append(ChatMessage(kind: .agent("Це демо-режим: сервер не підключено.")))
                return
            }
            do {
                let response = try await api.chat(text, conversationId: conversationId)
                conversationId = response.conversationId
                if let report = response.report {
                    messages.append(ChatMessage(kind: .report(ReportAnswer(dto: report, markdown: response.reply))))
                } else if !response.reply.isEmpty {
                    messages.append(ChatMessage(kind: .agent(response.reply)))
                }
                if let afford = response.afford {
                    messages.append(ChatMessage(kind: .afford(afford)))
                }
                if let card = response.card {
                    messages.append(ChatMessage(kind: .card(card)))
                }
                if let choices = response.choices, !choices.isEmpty {
                    messages.append(ChatMessage(kind: .choices(choices, selected: nil)))
                }
                for dto in response.pendingActions {
                    messages.append(ChatMessage(kind: .action(PendingAction(dto: dto))))
                }
                isOffline = false
            } catch {
                if Task.isCancelled {
                    messages.append(ChatMessage(kind: .agent("Зупинив. Якщо треба, спитай ще раз 🙂")))
                } else if case APIError.offline = error as? APIError ?? .badResponse {
                    if let index = messages.firstIndex(where: { $0.id == messageID }) {
                        messages[index].kind = .user(text, failed: true)
                    }
                    isOffline = true
                } else {
                    messages.append(ChatMessage(kind: .agent("⚠️ \(error.localizedDescription)")))
                }
            }
        }
    }

    func confirm(_ actionID: String) {
        respond(to: actionID, newStatus: .confirmed) { api, id, conversation in
            try await api.confirm(actionId: id, conversationId: conversation)
        }
    }

    func cancel(_ actionID: String) {
        respond(to: actionID, newStatus: .cancelled) { api, id, conversation in
            try await api.cancel(actionId: id, conversationId: conversation)
            return nil
        }
    }

    func refresh(_ actionID: String) {
        guard api != nil else {
            updateAction(actionID) { $0.createdAt = .now; $0.status = .pending }
            return
        }
        input = "Запропонуй, будь ласка, ще раз останню дію"
        send()
    }

    func choose(_ option: String, in messageID: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == messageID }),
              case .choices(let options, nil) = messages[index].kind else { return }
        messages[index].kind = .choices(options, selected: option)
        if api != nil {
            input = option
            send()
        }
    }

    private func respond(to actionID: String, newStatus: PendingAction.Status,
                         call: @escaping (APIClient, String, String?) async throws -> ConfirmResultDTO?) {
        guard let api else {
            updateAction(actionID) { $0.status = newStatus }
            return
        }
        Task {
            do {
                let result = try await call(api, actionID, conversationId)
                updateAction(actionID) {
                    $0.status = newStatus
                    $0.resultIds = result?.openableIds ?? []
                    $0.budgetAlerts = result?.budgetAlerts ?? []
                }
            } catch APIError.expired(_) {
                updateAction(actionID) { $0.createdAt = .distantPast }
            } catch {
                messages.append(ChatMessage(kind: .agent("⚠️ \(error.localizedDescription)")))
            }
        }
    }

    private func updateAction(_ actionID: String, _ change: (inout PendingAction) -> Void) {
        for index in messages.indices {
            if case .action(var action) = messages[index].kind, action.id == actionID {
                change(&action)
                messages[index].kind = .action(action)
            }
        }
    }
}

extension PendingAction {
    init(dto: PendingActionDTO) {
        let kind: Kind
        switch dto.preview {
        case .save(let preview):
            kind = .save(preview.expenses.enumerated().map { index, e in
                Expense(id: -(index + 1), item: e.item, amount: e.amount, quantity: e.quantity,
                        currency: e.currency, category: e.category, merchant: e.merchant ?? preview.merchant,
                        spentOn: e.spentOn, amountEur: e.currency == "EUR" ? e.amount : nil)
            })

        case .update(let preview):
            let expense = preview.expense?.expense
            let newCurrency = preview.changes.first { FieldNames.isCurrency($0.key) }?.value.new
            let changes = preview.changes
                .sorted { FieldNames.order($0.key) < FieldNames.order($1.key) }
                .map { key, change in
                    let currency = FieldNames.isEur(key) ? "EUR" : (expense?.currency ?? "EUR")
                    return FieldChange(label: FieldNames.label(key),
                                       old: FieldNames.display(key, change.old, currency: currency),
                                       new: FieldNames.display(key, change.new, currency: FieldNames.isEur(key) ? "EUR" : newCurrency ?? currency))
                }
            let title = [expense?.category.title, expense?.merchant ?? preview.item].compactMap { $0 }.joined(separator: " · ")
            let summary = changes.map { "\($0.label): \($0.new)" }.joined(separator: ", ")
            kind = .update(UpdatePreview(title: title, expense: expense, changes: changes, note: preview.note,
                                         resultText: "\(expense?.merchant ?? preview.item) · \(summary)",
                                         keptText: "\(expense?.merchant ?? preview.item) без змін"))

        case .income(let preview):
            kind = .income(preview.incomes)

        case .shared(let preview):
            kind = .shared(partner: preview.partnerName, items: preview.expenses)

        case .delete(let preview):
            kind = .delete(Expense(id: preview.id, item: preview.item, amount: preview.amount,
                                   currency: preview.currency, category: preview.category ?? .other,
                                   merchant: preview.merchant, spentOn: preview.spentOn,
                                   amountEur: preview.amountEur))
        }
        self.init(id: dto.actionId, kind: kind, createdAt: .now)
        if case .save(let preview) = dto.preview { debts = preview.debts ?? [] }
    }
}

private enum FieldNames {
    private static let all: [(key: String, label: String)] = [
        ("item", "Назва"), ("amount", "Сума"), ("currency", "Валюта"), ("quantity", "Кількість"),
        ("amounteur", "≈ EUR"), ("category", "Категорія"), ("merchant", "Магазин"), ("spenton", "Дата"),
    ]

    private static func normalized(_ key: String) -> String {
        key.replacingOccurrences(of: "_", with: "").lowercased()
    }

    static func label(_ key: String) -> String {
        all.first { $0.key == normalized(key) }?.label ?? key
    }

    static func order(_ key: String) -> Int {
        all.firstIndex { $0.key == normalized(key) } ?? all.count
    }

    static func isEur(_ key: String) -> Bool { normalized(key) == "amounteur" }
    static func isCurrency(_ key: String) -> Bool { normalized(key) == "currency" }

    static func display(_ key: String, _ value: String, currency: String) -> String {
        switch normalized(key) {
        case "amount", "amounteur":
            guard let number = Decimal(string: value) else { return value }
            return Money.format(number, currency)
        case "category":
            return ExpenseCategory(rawValue: value)?.title ?? value
        default:
            return value
        }
    }
}

extension ReportAnswer {
    init(dto: ReportDTO, markdown: String) {
        self.init(markdown: markdown,
                  bars: dto.bars.map { (label: $0.label, value: $0.value) },
                  highlightedBar: dto.highlighted,
                  stores: dto.stores.map { (name: $0.name, count: "\($0.count) \(Plural.records($0.count))", total: $0.total) },
                  currency: dto.currency,
                  category: dto.category)
    }
}

extension ChatViewModel {
    static var demo: ChatViewModel {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
        let jeans = Expense(id: 101, item: "Джинси", amount: 39.99, currency: "EUR", category: .clothes,
                            merchant: "NewYorker", spentOn: yesterday, amountEur: 39.99)
        let tshirt = Expense(id: 102, item: "Футболка", amount: 12.00, currency: "EUR", category: .clothes,
                             merchant: "NewYorker", spentOn: yesterday, amountEur: 12.00)
        let billa = MockData.recent[2]
        let bolt = MockData.recent[3]
        let pharmacy = Expense(id: 105, item: "Ліки", amount: 386, currency: "UAH", category: .health,
                               merchant: "Аптека АНЦ", spentOn: .now, amountEur: nil)

        return ChatViewModel(messages: [
            ChatMessage(kind: .timestamp("Сьогодні · 08:15")),
            ChatMessage(kind: .user("аптека 386 гривень")),
            ChatMessage(kind: .action(PendingAction(id: "a0", kind: .save([pharmacy]),
                                                    createdAt: .now.addingTimeInterval(-552)))),

            ChatMessage(kind: .timestamp("Сьогодні · 21:14")),
            ChatMessage(kind: .user("вчора в NewYorker купив джинси за 39.99 і футболку за 12")),
            ChatMessage(kind: .agent("Розклав на дві покупки. Глянь, чи все так 👇")),
            ChatMessage(kind: .action(PendingAction(id: "a1", kind: .save([jeans, tshirt]),
                                                    createdAt: .now.addingTimeInterval(-18)))),

            ChatMessage(kind: .user("скільки пішло на продукти цього місяця?")),
            ChatMessage(kind: .report(ReportAnswer(
                markdown: "На продукти в жовтні — **412,30 €**, на 8% менше, ніж у вересні. Найдорожчий — 2-й тиждень.",
                bars: [("1–7", 96.2), ("8–14", 128.4), ("15–21", 104.9), ("22–31", 82.8)],
                highlightedBar: 1,
                stores: [("Billa", "7 чеків", 186.40), ("Lidl", "5 чеків", 142.10), ("Сільпо", "2 чеки", 83.80)]
            ))),

            ChatMessage(kind: .user("Billa 18-го була 468,30 крон, а не 486,30")),
            ChatMessage(kind: .agent("Є чек Billa від 18 жовтня на 486,30 Kč. Це новий чек чи виправити наявний?")),
            ChatMessage(kind: .choices(["Додати новий", "Виправити наявний"], selected: "Виправити наявний")),
            ChatMessage(kind: .action(PendingAction(id: "a2", kind: .update(UpdatePreview(
                title: "Продукти · Billa",
                expense: billa,
                changes: [FieldChange(label: "Сума", old: "486,30 Kč", new: "468,30 Kč"),
                          FieldChange(label: "≈ EUR", old: "19,42 €", new: "18,70 €")],
                note: "Курс НБУ на 18.10: 1 € = 25,04 Kč",
                resultText: "Billa · 468,30 Kč ≈ 18,70 €",
                keptText: "Billa залишилась 486,30 Kč"
            )), createdAt: .now.addingTimeInterval(-165)))),

            ChatMessage(kind: .user("і видали Bolt за 18-те, платив друг")),
            ChatMessage(kind: .action(PendingAction(id: "a3", kind: .delete(bolt),
                                                    createdAt: .now.addingTimeInterval(-2)))),
        ])
    }
}
