import SwiftUI

struct ExpenseFormView: View {
    @State private var model: ExpenseFormModel
    var onSaved: (Expense) -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: Field?
    @State private var isCategoryOpen = false

    private enum Field { case amount, item, merchant, bank }

    init(mode: ExpenseFormModel.Mode, api: APIClient?, onSaved: @escaping (Expense) -> Void = { _ in }) {
        _model = State(initialValue: ExpenseFormModel(mode: mode, api: api))
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    amountBlock
                    fieldsCard
                    bankBlock
                    if let error = model.errorMessage {
                        Label(error, systemImage: "wifi.exclamationmark")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.redText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Theme.redSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.bg)
            .navigationTitle(model.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Скасувати") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                saveButton
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .background(Theme.bg)
            }
            .sheet(isPresented: $isCategoryOpen) {
                CategoryPickerSheet(selection: $model.category)
                    .presentationDetents([.height(360)])
                    .presentationCornerRadius(34)
            }
            .onAppear {
                if !model.isEditing { focus = .amount }
            }
        }
    }

    private var amountBlock: some View {
        VStack(spacing: 8) {
            TextField("0,00", text: $model.amountText)
                .keyboardType(.decimalPad)
                .focused($focus, equals: .amount)
                .font(.system(size: 54, weight: .bold))
                .tracking(-1.8)
                .monospacedDigit()
                .multilineTextAlignment(.center)
                .foregroundStyle(model.amountError == nil ? Theme.ink : Theme.ink3)
                .tint(model.amountError == nil ? Theme.accent : Theme.red)
                .minimumScaleFactor(0.5)

            Menu {
                Picker("Валюта", selection: $model.currency) {
                    ForEach(Money.currencies, id: \.self) { code in
                        Text("\(code) \(Money.symbols[code] ?? "")").tag(code)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("\(model.currency) \(Money.symbols[model.currency] ?? "")")
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.ink2)
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .padding(.leading, 14)
                .padding(.trailing, 10)
                .frame(height: 34)
                .card(radius: 17)
            }

            if let error = model.amountError {
                Label(error, systemImage: "exclamationmark.circle.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.redText)
            }
        }
        .padding(.vertical, 8)
        .animation(.snappy, value: model.amountError)
    }

    private var fieldsCard: some View {
        VStack(spacing: 0) {
            FormRow(label: "Назва") {
                TextField("Що купив", text: $model.item)
                    .multilineTextAlignment(.trailing)
                    .focused($focus, equals: .item)
                    .submitLabel(.next)
                    .onSubmit { focus = .merchant }
            }
            FormDivider()
            FormRow(label: "Категорія", verticalPadding: 8) {
                Button { isCategoryOpen = true } label: {
                    CategoryChip(category: model.category)
                }
                .buttonStyle(.plain)
            }
            FormDivider()
            FormRow(label: "Магазин") {
                TextField("необов'язково", text: $model.merchant)
                    .multilineTextAlignment(.trailing)
                    .focused($focus, equals: .merchant)
                    .submitLabel(.done)
            }
            FormDivider()
            FormRow(label: "Дата", verticalPadding: 6) {
                DatePicker("Дата", selection: $model.spentOn, in: ...Date(), displayedComponents: .date)
                    .labelsHidden()
            }
            FormDivider()
            FormRow(label: "Кількість", verticalPadding: 8) {
                QuantityStepper(value: $model.quantity)
            }
        }
        .font(.system(size: 16))
        .card(radius: 20)
    }

    private var bankBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            FormRow(label: "Реально списано банком, €") {
                TextField(model.bankPlaceholder, text: $model.bankText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .focused($focus, equals: .bank)
                    .fontWeight(model.bankText.isEmpty ? .regular : .semibold)
            }
            .font(.system(size: 16))
            .card(radius: 20)

            Text(model.bankError ?? "Заповни, якщо банк списав іншу суму (комісія, інший курс).")
                .font(.system(size: 12))
                .foregroundStyle(model.bankError == nil ? Theme.ink2 : Theme.redText)
                .padding(.horizontal, 16)
        }
    }

    private var saveButton: some View {
        Button {
            Task {
                if let saved = await model.save() {
                    onSaved(saved)
                    dismiss()
                } else if model.wasQueued {
                    dismiss()
                }
            }
        } label: {
            ZStack {
                if model.isSaving {
                    ProgressView().tint(.white)
                } else {
                    Text(model.saveTitle)
                }
            }
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(model.isValid ? .white : Theme.ink3)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(model.isValid ? Theme.accent : Theme.card2,
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!model.isValid || model.isSaving)
        .padding(.bottom, 8)
    }
}

struct FormRow<Content: View>: View {
    let label: String
    var verticalPadding: CGFloat = 13
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 12) {
            Text(label)
                .foregroundStyle(Theme.ink2)
                .layoutPriority(1)
            Spacer(minLength: 8)
            content
                .foregroundStyle(Theme.ink)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, verticalPadding)
        .frame(minHeight: 48)
    }
}

struct FormDivider: View {
    var body: some View {
        Rectangle().fill(Theme.line).frame(height: 1)
    }
}

struct CategoryChip: View {
    let category: ExpenseCategory

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: category.symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(category.color)
            Text(category.title)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.ink)
        }
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .padding(.vertical, 5)
        .background(category.color.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct QuantityStepper: View {
    @Binding var value: Int

    var body: some View {
        HStack(spacing: 0) {
            stepButton("minus", isEnabled: value > 1) { value -= 1 }
            Text("\(value)")
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
                .frame(minWidth: 24)
            stepButton("plus", isEnabled: value < 999) { value += 1 }
        }
        .background(Theme.card2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .sensoryFeedback(.selection, trigger: value)
    }

    private func stepButton(_ symbol: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isEnabled ? Theme.ink : Theme.ink3)
                .frame(width: 44, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(symbol == "plus" ? "Більше" : "Менше")
    }
}

extension Money {
    static let currencies = ["EUR", "UAH", "CZK", "PLN", "USD", "GBP"]
}

#Preview("Нова") {
    Color.gray.sheet(isPresented: .constant(true)) {
        ExpenseFormView(mode: .create, api: nil)
    }
}

#Preview("Редагування") {
    var expense = MockData.recent[2]
    expense.amount = 0
    return Color.gray.sheet(isPresented: .constant(true)) {
        ExpenseFormView(mode: .edit(expense), api: nil)
    }
    .preferredColorScheme(.dark)
}
