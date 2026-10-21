import SwiftUI

struct MonthPickerSheet: View {
    let selected: Date
    var onSelect: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var year: Int
    private let calendar = Calendar.current
    private static let months = ["Січ", "Лют", "Бер", "Кві", "Тра", "Чер", "Лип", "Сер", "Вер", "Жов", "Лис", "Гру"]

    init(selected: Date, onSelect: @escaping (Date) -> Void) {
        self.selected = selected
        self.onSelect = onSelect
        _year = State(initialValue: Calendar.current.component(.year, from: selected))
    }

    private var thisYear: Int { calendar.component(.year, from: .now) }
    private var thisMonth: Int { calendar.component(.month, from: .now) }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Button { year -= 1 } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Попередній рік")
                Spacer()
                Text(String(year)).font(.system(size: 20, weight: .bold)).monospacedDigit()
                Spacer()
                Button { year += 1 } label: { Image(systemName: "chevron.right") }
                    .disabled(year >= thisYear)
                    .accessibilityLabel("Наступний рік")
            }
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(Theme.accentText)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(1...12, id: \.self) { month in
                    let isFuture = year > thisYear || (year == thisYear && month > thisMonth)
                    let isSelected = year == calendar.component(.year, from: selected)
                        && month == calendar.component(.month, from: selected)
                    Button {
                        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: 1)) else { return }
                        onSelect(date)
                        dismiss()
                    } label: {
                        Text(Self.months[month - 1])
                            .font(.system(size: 16, weight: isSelected ? .bold : .medium))
                            .foregroundStyle(isSelected ? .white : (isFuture ? Theme.ink3 : Theme.ink))
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(isSelected ? Theme.accent : Theme.card,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(isFuture)
                }
            }

            Button("Цей місяць") {
                onSelect(.now)
                dismiss()
            }
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Theme.accentText)
        }
        .padding(20)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.bg)
    }
}
