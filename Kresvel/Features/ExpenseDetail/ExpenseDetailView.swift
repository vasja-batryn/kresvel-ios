import SwiftUI

struct ExpenseDetailView: View {
    @State private var expense: Expense
    let api: APIClient?
    var onChanged: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var isDeleteDialogShown = false
    @State private var isDeleting = false
    @State private var errorMessage: String?
    @State private var receipt: ReceiptDTO?
    @State private var openedReceipt: ReceiptDTO?

    init(expense: Expense, api: APIClient?, onChanged: @escaping () -> Void = {}) {
        _expense = State(initialValue: expense)
        self.api = api
        self.onChanged = onChanged
    }

    private var isEur: Bool { expense.currency == "EUR" }
    private var isBase: Bool { expense.currency == BaseCurrency.code }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                hero
                if expense.baseAmount == nil && !isBase {
                    rateBanner
                }
                infoCard
                if let receipt {
                    ReceiptCard(receipt: receipt,
                                onOpen: { openedReceipt = receipt },
                                onSetReturnDays: { days in Task { await setReturnDays(days) } })
                }
                if let raw = expense.rawText, !raw.isEmpty, raw != Self.formMarker {
                    originalMessage(raw)
                }
                if let errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.redText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Theme.redSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .background(Theme.bg)
        .navigationTitle("Витрата")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: shareText) {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .safeAreaInset(edge: .bottom) { actions }
        .task { await loadReceipt() }
        .fullScreenCover(item: $openedReceipt) { opened in
            ReceiptViewer(receipt: opened, api: api) { receipt = $0 }
        }
        .sheet(isPresented: $isEditing) {
            ExpenseFormView(mode: .edit(expense), api: api) { updated in
                expense = updated
                errorMessage = nil
                onChanged()
            }
        }
        .confirmationDialog("Видалити «\(expense.item)»?", isPresented: $isDeleteDialogShown,
                            titleVisibility: .visible) {
            Button("Видалити", role: .destructive) { Task { await delete() } }
            Button("Скасувати", role: .cancel) {}
        } message: {
            Text("Запис зникне зі звітів.")
        }
    }

    private func loadReceipt() async {
        guard let api, let id = expense.receiptId else { return }
        receipt = try? await api.receipt(id: id)
    }

    private func setReturnDays(_ days: Int) async {
        guard let api, let current = receipt else { return }
        do {
            let updated = try await api.updateReceipt(id: current.id, ReceiptPatchDTO(returnDays: days))
            receipt = updated
            ReturnReminder.cancel(receiptId: updated.id)
            if updated.returnDays != nil {
                let granted = await ReturnReminder.schedule(for: updated, itemTitle: expense.item)
                if !granted { errorMessage = "Термін збережено, але сповіщення вимкнені в Налаштуваннях iPhone." }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private var hero: some View {
        VStack(spacing: 6) {
            CategoryIcon(category: expense.category, size: 56)
            Text([expense.category.title, expense.merchant].compactMap { $0 }.joined(separator: " · "))
                .font(.system(size: 15))
                .foregroundStyle(Theme.ink2)
                .padding(.top, 4)
            Text(Money.format(expense.amount, expense.currency))
                .font(.system(size: 46, weight: .bold))
                .tracking(-1.6)
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if !isBase {
                if let base = expense.baseAmount {
                    Text("≈ \(Money.format(base))")
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.ink2)
                } else {
                    HStack(spacing: 6) {
                        Text("≈ \(BaseCurrency.symbol) — уточнюється")
                        ProgressView().controlSize(.mini)
                    }
                    .font(.system(size: 17))
                    .foregroundStyle(Theme.ink2)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    private var rateBanner: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "clock")
                .font(.system(size: 19))
                .foregroundStyle(Theme.warn)
            Text("Курс НБУ на \(DetailDates.dayMonth(expense.spentOn)) був недоступний, тому суму в основній валюті ще не пораховано. Суму в € можна вписати вручну через «Редагувати».")
                .font(.system(size: 14))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .background(Theme.warnSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var infoCard: some View {
        VStack(spacing: 0) {
            if let merchant = expense.merchant {
                InfoRow(label: "Магазин") { Text(merchant) }
                FormDivider()
            }
            InfoRow(label: "Дата") { Text(DetailDates.long(expense.spentOn)) }
            FormDivider()
            InfoRow(label: "Кількість") { Text("\(expense.quantity)") }
            if !isEur {
                FormDivider()
                InfoRow(label: "Курс, \(DetailDates.dayMonth(expense.spentOn))") {
                    if let rate = expense.fxRate, rate > 0 {
                        Text("1 € = \(Money.format(1 / rate, expense.currency))")
                    } else {
                        Text("очікується").foregroundStyle(Theme.ink2)
                    }
                }
                FormDivider()
                InfoRow(label: "У євро") {
                    if let eur = expense.amountEur {
                        Text(Money.format(eur, "EUR")).fontWeight(.semibold)
                    } else {
                        Button("Додати") { isEditing = true }
                            .foregroundStyle(Theme.accentText)
                    }
                }
            } else if let eur = expense.amountEur, eur != expense.amount {
                FormDivider()
                InfoRow(label: "Списано банком") {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(Money.format(eur, "EUR")).fontWeight(.semibold)
                        Text("\(eur > expense.amount ? "+" : "−")\(Money.format(abs(eur - expense.amount), "EUR")) комісія")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.warn)
                    }
                }
            }
        }
        .font(.system(size: 15))
        .monospacedDigit()
        .card(radius: 22)
    }

    private func originalMessage(_ raw: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Оригінальне повідомлення", systemImage: "quote.opening")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.ink2)
            Text("«\(raw)»")
                .font(.system(size: 16))
                .foregroundStyle(Theme.ink)
            if let createdAt = expense.createdAt {
                Text("\(raw.hasPrefix("чек:") ? "Чек" : "Чат") · \(DayText.short(createdAt)), \(DetailDates.time(createdAt))")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.ink2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .card(radius: 22)
    }

    private var actions: some View {
        HStack(spacing: 10) {
            Button { isEditing = true } label: {
                Label("Редагувати", systemImage: "pencil")
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .card(radius: 18)
            }
            Button { isDeleteDialogShown = true } label: {
                ZStack {
                    if isDeleting {
                        ProgressView().tint(Theme.redText)
                    } else {
                        Label("Видалити", systemImage: "trash")
                    }
                }
                .foregroundStyle(Theme.redText)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(Theme.redSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .disabled(isDeleting)
        }
        .buttonStyle(.plain)
        .font(.system(size: 17, weight: .semibold))
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(Theme.bg)
    }

    private func delete() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await api?.deleteExpense(id: expense.id)
            onChanged()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private var shareText: String {
        var text = "\(expense.item): \(Money.format(expense.amount, expense.currency))"
        if !isBase, let base = expense.baseAmount { text += " (≈ \(Money.format(base)))" }
        if let merchant = expense.merchant { text += ", \(merchant)" }
        return text + ", \(DetailDates.long(expense.spentOn))"
    }

    static let formMarker = "форма в застосунку"
}

private struct InfoRow<Value: View>: View {
    let label: String
    @ViewBuilder var value: Value

    var body: some View {
        HStack(spacing: 12) {
            Text(label).foregroundStyle(Theme.ink2)
            Spacer(minLength: 8)
            value
                .fontWeight(.medium)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

enum DetailDates {
    private static let longFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "uk_UA")
        f.dateFormat = "EEEEEE, d MMMM yyyy"
        return f
    }()

    private static let dayMonthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "dd.MM"
        return f
    }()

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    static func long(_ date: Date) -> String { longFormatter.string(from: date) }
    static func dayMonth(_ date: Date) -> String { dayMonthFormatter.string(from: date) }
    static func time(_ date: Date) -> String { timeFormatter.string(from: date) }
}

#Preview("4a · Деталі") {
    var expense = MockData.recent[2]
    expense.rawText = "чек з Billa 486,30 крон, продукти"
    expense.fxRate = 0.03994
    expense.createdAt = .now
    return NavigationStack {
        ExpenseDetailView(expense: expense, api: nil)
    }
}

#Preview("4b · Курс недоступний") {
    var expense = MockData.recent[4]
    expense.amountEur = nil
    return NavigationStack {
        ExpenseDetailView(expense: expense, api: nil)
    }
    .preferredColorScheme(.dark)
}
