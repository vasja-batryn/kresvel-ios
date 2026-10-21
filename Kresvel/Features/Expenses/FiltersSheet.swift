import SwiftUI

struct FiltersSheet: View {
    @Bindable var model: ExpensesViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var categories: Set<ExpenseCategory> = []
    @State private var currency: String?
    @State private var period: ExpensePeriod = .month

    private let currencies = ["EUR", "CZK", "UAH", "USD", "PLN", "GBP"]

    private var previewCount: Int? {
        guard period == model.period else { return nil }
        return model.expenses.filter {
            (categories.isEmpty || categories.contains($0.category)) && (currency == nil || $0.currency == currency)
        }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text("Фільтри")
                    .font(.system(size: 22, weight: .bold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.ink2)
                        .frame(width: 34, height: 34)
                        .background(Theme.card2, in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 20)

            section("Категорія") {
                FlowLayout(spacing: 8) {
                    ForEach(ExpenseCategory.ordered) { category in
                        let isOn = categories.contains(category)
                        Button {
                            if isOn { categories.remove(category) } else { categories.insert(category) }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: category.symbol)
                                    .font(.system(size: 14))
                                    .foregroundStyle(isOn ? .white : category.color)
                                Text(category.title)
                            }
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(isOn ? .white : Theme.ink)
                            .padding(.leading, 10)
                            .padding(.trailing, 12)
                            .frame(height: 36)
                            .background(isOn ? Theme.accent : Theme.card, in: Capsule())
                            .overlay(Capsule().stroke(isOn ? .clear : Theme.line))
                        }
                        .buttonStyle(.plain)
                    }
                }
                if !categories.isEmpty {
                    Text("Вибрано: " + ExpenseCategory.ordered.filter(categories.contains).map(\.title).joined(separator: ", "))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.ink2)
                }
            }

            section("Валюта") {
                FlowLayout(spacing: 6) {
                    pill("Усі", isOn: currency == nil) { currency = nil }
                    ForEach(currencies, id: \.self) { code in
                        pill(code, isOn: currency == code) { currency = code }
                    }
                }
            }

            section("Період") {
                Picker("Період", selection: $period) {
                    ForEach(ExpensePeriod.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Spacer()

            HStack(spacing: 10) {
                Button {
                    categories = []
                    currency = nil
                    period = .month
                } label: {
                    Text("Скинути")
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(Theme.card2, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                Button(action: apply) {
                    Text(previewCount.map { "Показати \($0) \(Plural.records($0))" } ?? "Показати")
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .layoutPriority(1)
            }
            .font(.system(size: 17, weight: .semibold))
            .buttonStyle(.plain)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 20)
        .foregroundStyle(Theme.ink)
        .background(Theme.bg)
        .onAppear {
            categories = model.categories
            currency = model.currency
            period = model.period
        }
    }

    private func apply() {
        model.categories = categories
        model.currency = currency
        model.period = period
        dismiss()
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.ink2)
            content()
        }
    }

    private func pill(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: isOn ? .semibold : .regular))
                .foregroundStyle(isOn ? .white : Theme.ink)
                .padding(.horizontal, 13)
                .frame(height: 34)
                .background(isOn ? Theme.accent : Theme.card, in: Capsule())
                .overlay(Capsule().stroke(isOn ? .clear : Theme.line))
        }
        .buttonStyle(.plain)
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].indices.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            let isFirst = rows[rows.count - 1].indices.isEmpty
            rows[rows.count - 1].indices.append(index)
            rows[rows.count - 1].width += isFirst ? size.width : size.width + spacing
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}
