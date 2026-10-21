import SwiftUI

struct BaseCurrencySheet: View {
    var onSaved: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selected = BaseCurrency.code
    @State private var isSaving = false
    @State private var errorMessage: String?
    private let api = APIClient()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Основна валюта")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button {
                    Task { await save() }
                } label: {
                    if isSaving { ProgressView() } else { Text("Готово").fontWeight(.semibold) }
                }
                .disabled(isSaving)
            }
            Text("У ній рахуємо підсумки. Інші валюти перерахуємо за курсом НБУ на дату покупки.")
                .font(.system(size: 14))
                .foregroundStyle(Theme.ink2)

            VStack(spacing: 0) {
                ForEach(BaseCurrency.all, id: \.self) { code in
                    if code != BaseCurrency.all.first { FormDivider() }
                    row(code)
                }
            }
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            Text(errorMessage ?? "Старі записи перерахуємо за курсом НБУ на дату кожної покупки. Оригінальні суми не зміняться.")
                .font(.system(size: 13))
                .foregroundStyle(errorMessage == nil ? Theme.ink2 : Theme.red)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(20)
        .background(Theme.bg)
    }

    private func row(_ code: String) -> some View {
        Button { selected = code } label: {
            HStack(spacing: 12) {
                Text(BaseCurrency.symbols[code] ?? code)
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 34, height: 34)
                    .background(Theme.card2, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(BaseCurrency.titles[code] ?? code).foregroundStyle(Theme.ink)
                    Text(code).font(.system(size: 12)).foregroundStyle(Theme.ink2)
                }
                Spacer()
                if code == selected {
                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Theme.accentText)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func save() async {
        guard selected != BaseCurrency.code else { return dismiss() }
        isSaving = true
        defer { isSaving = false }
        do {
            let saved = try await api.updateSettings(SettingsDTO(baseCurrency: selected))
            BaseCurrency.save(saved.baseCurrency)
            onSaved(saved.baseCurrency)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    BaseCurrencySheet(onSaved: { _ in })
}
