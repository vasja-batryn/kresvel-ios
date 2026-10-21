import SwiftUI
import UniformTypeIdentifiers

struct ImportView: View {
    var onChanged: () -> Void = {}

    @State private var statement: ImportDTO?
    @State private var selected: Set<Int> = []
    @State private var categories: [Int: ExpenseCategory] = [:]
    @State private var editing: ImportRowDTO?
    @State private var picking = false
    @State private var working = false
    @State private var savedCount: Int?
    @State private var errorMessage: String?
    private let api = APIClient()

    var body: some View {
        List {
            if let statement {
                Section { ImportSummary(statement: statement, selected: selected.count) }
                Section {
                    ForEach(statement.rows) { row in
                        ImportRowView(row: row, category: category(of: row), isSelected: selected.contains(row.index),
                                      onToggle: { toggle(row) }, onCategory: { editing = row })
                    }
                } header: {
                    HStack {
                        Text("Операції")
                        Spacer()
                        Button(selected.count == statement.rows.count ? "Зняти всі" : "Вибрати всі") {
                            selected = selected.count == statement.rows.count ? [] : Set(statement.rows.map(\.index))
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .textCase(nil)
                    }
                }
            } else {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        if let savedCount {
                            Label("Записано витрат: \(savedCount)", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(Theme.accentText)
                        }
                        Text("Експортуй виписку з банку у форматі CSV (у Monobank: рахунок → виписка → CSV; у Revolut: Statement → Excel/CSV) і вибери файл. Перед записом покажу кожен рядок.")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.ink2)
                        Button {
                            picking = true
                        } label: {
                            Label(savedCount == nil ? "Вибрати файл CSV" : "Ще одна виписка", systemImage: "doc.badge.plus")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .disabled(working)
                    }
                    .padding(.vertical, 4)
                }
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(Theme.redText) }
            }
        }
        .overlay {
            if working {
                VStack(spacing: 10) {
                    ProgressView()
                    Text(statement == nil ? "Читаю виписку і розкладаю по категоріях…" : "Записую…")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.ink2)
                }
                .padding(20)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .safeAreaInset(edge: .bottom) {
            if statement != nil {
                Button {
                    Task { await save() }
                } label: {
                    Text("Записати \(selected.count)")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .disabled(selected.isEmpty || working)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Імпорт виписки")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            if statement != nil {
                Button("Скасувати") { reset() }
            }
        }
        .fileImporter(isPresented: $picking,
                      allowedContentTypes: [.commaSeparatedText, .plainText, .text]) { result in
            Task { await upload(result) }
        }
        .sheet(item: $editing) { row in
            CategoryPickerSheet(selection: Binding(
                get: { category(of: row) },
                set: { categories[row.index] = $0 }))
        }
    }

    private func category(of row: ImportRowDTO) -> ExpenseCategory {
        categories[row.index] ?? row.category
    }

    private func toggle(_ row: ImportRowDTO) {
        if selected.contains(row.index) { selected.remove(row.index) } else { selected.insert(row.index) }
    }

    private func reset() {
        statement = nil
        selected = []
        categories = [:]
    }

    private func upload(_ result: Result<URL, Error>) async {
        errorMessage = nil
        savedCount = nil
        working = true
        defer { working = false }
        do {
            let url = try result.get()
            let granted = url.startAccessingSecurityScopedResource()
            defer { if granted { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            let loaded = try await api.uploadStatement(data, filename: url.lastPathComponent)
            statement = loaded
            selected = Set(loaded.rows.filter(\.selected).map(\.index))
            categories = [:]
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save() async {
        guard let statement else { return }
        working = true
        defer { working = false }
        do {
            let rows = statement.rows.filter { selected.contains($0.index) }
                .map { (index: $0.index, category: categories[$0.index]) }
            savedCount = try await api.confirmImport(id: statement.importId, rows: rows)
            reset()
            onChanged()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ImportSummary: View {
    let statement: ImportDTO
    let selected: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(statement.fileName)
                .font(.system(size: 13))
                .foregroundStyle(Theme.ink2)
            Text("Вибрано \(selected) з \(statement.rows.count)")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.ink)
            ForEach(lines, id: \.self) { line in
                Text(line).font(.system(size: 14)).foregroundStyle(Theme.ink2)
            }
        }
        .padding(.vertical, 4)
    }

    private var lines: [String] {
        let duplicates = statement.rows.filter { $0.duplicateOf != nil }.count
        let transfers = statement.rows.filter(\.transfer).count
        var result: [String] = []
        if duplicates > 0 { result.append("Вже записані раніше: \(duplicates) — без галочки") }
        if transfers > 0 { result.append("Схожі на перекази чи зняття готівки: \(transfers) — без галочки") }
        let reasons = ["income": "доходи й повернення", "cancelled": "скасовані",
                       "currency": "невідома валюта", "unreadable": "не вдалося прочитати"]
        let skipped = statement.skipped.filter { $0.value > 0 }.sorted { $0.key < $1.key }
            .map { "\(reasons[$0.key] ?? $0.key) \($0.value)" }
        if !skipped.isEmpty { result.append("Пропущено: " + skipped.joined(separator: ", ")) }
        return result
    }
}

struct ImportRowView: View {
    let row: ImportRowDTO
    let category: ExpenseCategory
    let isSelected: Bool
    let onToggle: () -> Void
    let onCategory: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(isSelected ? Theme.accentText : Theme.ink2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isSelected ? "Не записувати" : "Записати")

            Button(action: onCategory) {
                Image(systemName: category.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(category.color)
                    .frame(width: 36, height: 36)
                    .background(category.color.opacity(0.12), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Категорія: \(category.title)")

            VStack(alignment: .leading, spacing: 2) {
                Text(row.merchant.map { "\(row.item) · \($0)" } ?? row.item)
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text("\(ReportDates.dayMonth(row.spentOn)) · \(row.description)")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(1)
                if row.duplicateOf != nil || row.transfer {
                    Text(row.duplicateOf != nil ? "вже є в записах" : "схоже на переказ")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.warn)
                }
            }
            Spacer(minLength: 8)
            Text(Money.format(row.amount, row.currency))
                .font(.system(size: 16, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(isSelected ? Theme.ink : Theme.ink2)
        }
        .opacity(isSelected ? 1 : 0.6)
    }
}
