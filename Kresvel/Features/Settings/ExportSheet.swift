import SwiftUI

enum ExportPeriod: String, CaseIterable, Identifiable {
    case thisMonth, lastMonth, thisYear, all

    var id: Self { self }

    var title: String {
        switch self {
        case .thisMonth: ReportDates.monthYear(.now)
        case .lastMonth: ReportDates.monthYear(Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now)
        case .thisYear:  "\(Calendar.current.component(.year, from: .now)) рік"
        case .all:       "Усе"
        }
    }

    var range: (from: Date?, to: Date?) {
        let calendar = Calendar.current
        switch self {
        case .thisMonth:
            return (calendar.dateInterval(of: .month, for: .now)?.start, .now)
        case .lastMonth:
            guard let previous = calendar.date(byAdding: .month, value: -1, to: .now),
                  let interval = calendar.dateInterval(of: .month, for: previous) else { return (nil, nil) }
            return (interval.start, calendar.date(byAdding: .day, value: -1, to: interval.end))
        case .thisYear:
            return (calendar.dateInterval(of: .year, for: .now)?.start, .now)
        case .all:
            return (nil, nil)
        }
    }

    var fileSuffix: String {
        let f = DateFormatter()
        switch self {
        case .thisMonth: f.dateFormat = "yyyy-MM"; return f.string(from: .now)
        case .lastMonth: f.dateFormat = "yyyy-MM"; return f.string(from: range.from ?? .now)
        case .thisYear:  f.dateFormat = "yyyy"; return f.string(from: .now)
        case .all:       return "all"
        }
    }
}

struct ExportSheet: View {
    let api: APIClient?
    @Environment(\.dismiss) private var dismiss

    @State private var period: ExportPeriod = .thisMonth
    @State private var isPDF = false
    @State private var includeOriginal = true
    @State private var expenses: [Expense] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var fileURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Експорт")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.ink2)
                        .frame(width: 34, height: 34)
                        .background(Theme.card2, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Закрити")
            }

            HStack(spacing: 10) {
                Button { isPDF = false } label: {
                    formatTile(symbol: "tablecells", title: "CSV", subtitle: "Для Excel і Numbers", isOn: !isPDF)
                }
                .buttonStyle(.plain)
                Button { isPDF = true } label: {
                    formatTile(symbol: "doc.richtext", title: "PDF-звіт", subtitle: "Підсумок і таблиця", isOn: isPDF)
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 0) {
                FormRow(label: "Період", verticalPadding: 6) {
                    Picker("Період", selection: $period) {
                        ForEach(ExportPeriod.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.menu)
                    .tint(Theme.ink)
                }
                FormDivider()
                FormRow(label: "Записів") {
                    if isLoading { ProgressView() } else { Text("\(expenses.count)").monospacedDigit() }
                }
                FormDivider()
                FormRow(label: "Оригінальні суми і курс", verticalPadding: 8) {
                    Toggle("", isOn: $includeOriginal).labelsHidden().tint(Theme.green)
                }
            }
            .font(.system(size: 16))
            .card(radius: 18)

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.redText)
            }

            exportButton
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.bg)
        .task(id: period) { await load() }
        .onChange(of: includeOriginal) { writeFile() }
        .onChange(of: isPDF) { writeFile() }
    }

    @ViewBuilder
    private var exportButton: some View {
        let label = HStack(spacing: 8) {
            Image(systemName: "square.and.arrow.up")
            Text("Експортувати")
        }
        .font(.system(size: 17, weight: .semibold))
        .frame(maxWidth: .infinity)
        .frame(height: 56)

        if let fileURL, !expenses.isEmpty {
            ShareLink(item: fileURL) {
                label
                    .foregroundStyle(.white)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        } else {
            label
                .foregroundStyle(Theme.ink3)
                .background(Theme.card2, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private func formatTile(symbol: String, title: String, subtitle: String, isOn: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 24))
                .foregroundStyle(isOn ? Theme.accentText : Theme.ink2)
            Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.ink)
            Text(subtitle).font(.system(size: 12)).foregroundStyle(Theme.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(isOn ? Theme.accentSoft : Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isOn ? Theme.accent : .clear, lineWidth: 2)
        }
        .opacity(isOn ? 1 : 0.6)
    }

    private func load() async {
        guard let api else { expenses = MockData.recent; writeFile(); return }
        isLoading = true
        defer { isLoading = false }
        let range = period.range
        do {
            expenses = try await api.expenses(from: range.from, to: range.to, limit: 100_000)
            errorMessage = nil
            writeFile()
        } catch is CancellationError {
            return
        } catch {
            if Task.isCancelled { return }
            errorMessage = error.localizedDescription
            expenses = []
            fileURL = nil
        }
    }

    private func writeFile() {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "kresvel-\(period.fileSuffix).\(isPDF ? "pdf" : "csv")")
        do {
            if isPDF {
                try ExpensesPDF.make(expenses, title: period.title, to: url)
            } else {
                try ExpensesCSV.make(expenses, includeOriginal: includeOriginal).write(to: url, atomically: true, encoding: .utf8)
            }
            fileURL = url
        } catch {
            errorMessage = "Не вдалося створити файл: \(error.localizedDescription)"
            fileURL = nil
        }
    }
}

enum ExpensesCSV {
    static func make(_ expenses: [Expense], includeOriginal: Bool) -> String {
        var header = ["Дата", "Назва", "Категорія", "Магазин", "Кількість", "Сума EUR"]
        if includeOriginal { header += ["Сума", "Валюта", "Курс до EUR"] }

        let rows = expenses.sorted { $0.spentOn < $1.spentOn }.map { e -> [String] in
            var row = [APIDates.day(e.spentOn), e.item, e.category.title, e.merchant ?? "",
                       "\(e.quantity)", e.amountEur.map { number($0) } ?? ""]
            if includeOriginal {
                row += [number(e.amount), e.currency, e.fxRate.map { number($0) } ?? ""]
            }
            return row
        }
        let lines = ([header] + rows).map { $0.map { escape($0) }.joined(separator: ",") }
        return "\u{FEFF}" + lines.joined(separator: "\r\n") + "\r\n"
    }

    private static func number(_ value: Decimal) -> String {
        NSDecimalNumber(decimal: value).stringValue
    }

    private static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

#Preview {
    Color.gray.sheet(isPresented: .constant(true)) {
        ExportSheet(api: nil).presentationDetents([.medium])
    }
}
