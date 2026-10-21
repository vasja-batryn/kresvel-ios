import SwiftUI

struct CategoriesView: View {
    var onChanged: () -> Void = {}

    @State private var categories = ExpenseCategory.ordered
    @State private var editing: ExpenseCategory?
    @State private var totals: [ExpenseCategory: Decimal] = [:]
    @State private var revision = 0
    @State private var isAdding = false
    @State private var pendingDelete: ExpenseCategory?
    @State private var errorMessage: String?
    private let api = APIClient()

    var body: some View {
        List {
            Section {
                ForEach(categories) { category in
                    Button { editing = category } label: {
                        HStack(spacing: 12) {
                            CategoryIcon(category: category, size: 36)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(category.title).font(.system(size: 16)).foregroundStyle(Theme.ink)
                                Text("\(Money.format(totals[category] ?? 0)) у \(monthName)")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.ink2)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .deleteDisabled(!category.isCustom)
                }
                .onDelete { offsets in pendingDelete = offsets.first.map { categories[$0] } }
                .onMove { from, to in
                    categories.move(fromOffsets: from, toOffset: to)
                    CategoryStyle.setOrder(categories)
                    onChanged()
                }
            } footer: {
                Text("Перетягни, щоб змінити порядок. Колір і іконку — натисни на категорію.")
            }

            Section {
                Button { isAdding = true } label: {
                    Label("Нова категорія", systemImage: "plus.circle.fill")
                        .foregroundStyle(Theme.accentText)
                }
            } footer: {
                Text(errorMessage ?? "Агент побачить нову категорію й почне розкладати туди покупки. Можна підказати йому в «Моїх правилах».")
                    .foregroundStyle(errorMessage == nil ? Theme.ink2 : Theme.redText)
            }
        }
        .id(revision)
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Категорії")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task {
            loadTotals()
            if await CustomCategories.refresh() { reload() }
        }
        .sheet(isPresented: $isAdding) {
            NewCategorySheet { created in
                CustomCategories.save(CustomCategories.all + [created])
                reload()
                onChanged()
            }
            .presentationDetents([.large])
        }
        .alert(deleteTitle, isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("Видалити", role: .destructive) {
                if let category = pendingDelete { Task { await delete(category) } }
            }
            Button("Скасувати", role: .cancel) {}
        } message: {
            Text("Витрати з неї не зникнуть, а перейдуть в «Інше».")
        }
        .sheet(item: $editing) { category in
            CategoryStyleSheet(category: category) {
                revision += 1
                onChanged()
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var monthName: String {
        HomeSummary.make(current: [], previous: []).monthName
    }

    private var deleteTitle: String {
        "Видалити «\(pendingDelete?.title ?? "")»?"
    }

    private func reload() {
        categories = ExpenseCategory.ordered
        revision += 1
    }

    private func delete(_ category: ExpenseCategory) async {
        do {
            try await api.deleteCategory(key: category.rawValue)
            CustomCategories.save(CustomCategories.all.filter { $0.key != category.rawValue })
            CategoryStyle.set(symbol: nil, colorHex: nil, for: category)
            errorMessage = nil
            reload()
            onChanged()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadTotals() {
        let start = HomeViewModel.monthStart(of: .now)
        let expenses = ExpenseStore.shared.expenses(from: start, to: .now)
        totals = Dictionary(grouping: expenses, by: \.category)
            .mapValues { $0.compactMap(\.baseAmount).reduce(0, +) }
    }
}

struct CategoryStyleSheet: View {
    let category: ExpenseCategory
    var onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var colorHex: UInt32
    @State private var symbol: String

    init(category: ExpenseCategory, onSaved: @escaping () -> Void) {
        self.category = category
        self.onSaved = onSaved
        _colorHex = State(initialValue: CategoryStyle.colorHex(for: category) ?? category.defaultColorHex)
        _symbol = State(initialValue: category.symbol)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    StylePreview(colorHex: colorHex, symbol: symbol)
                    StylePicker(colorHex: $colorHex, symbol: $symbol)
                    Button("Повернути як було") {
                        CategoryStyle.set(symbol: nil, colorHex: nil, for: category)
                        onSaved()
                        dismiss()
                    }
                    .foregroundStyle(Theme.redText)
                    .frame(maxWidth: .infinity)
                }
                .padding(20)
            }
            .background(Theme.bg)
            .navigationTitle(category.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        CategoryStyle.set(symbol: symbol == category.defaultSymbol ? nil : symbol,
                                          colorHex: colorHex == category.defaultColorHex ? nil : colorHex,
                                          for: category)
                        onSaved()
                        dismiss()
                    }
                }
            }
        }
    }
}

struct NewCategorySheet: View {
    var onCreated: (CategoryDTO) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var colorHex: UInt32 = 0x8D6E4F
    @State private var symbol = "tag.fill"
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var isFocused: Bool
    private let api = APIClient()

    private var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    StylePreview(colorHex: colorHex, symbol: symbol)
                    TextField("Назва, напр. «Тютюн» чи «Кава»", text: $title)
                        .font(.system(size: 17))
                        .padding(14)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .focused($isFocused)
                        .submitLabel(.done)
                    if let errorMessage {
                        Text(errorMessage).font(.system(size: 13)).foregroundStyle(Theme.redText)
                    }
                    StylePicker(colorHex: $colorHex, symbol: $symbol)
                }
                .padding(20)
            }
            .background(Theme.bg)
            .navigationTitle("Нова категорія")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Створити") { Task { await create() } }
                            .disabled(cleanTitle.isEmpty || cleanTitle.count > 30)
                    }
                }
            }
            .onAppear { isFocused = true }
        }
    }

    private func create() async {
        isSaving = true
        defer { isSaving = false }
        do {
            let created = try await api.addCategory(NewCategoryDTO(title: cleanTitle, symbol: symbol, color: Int(colorHex)))
            onCreated(created)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct StylePreview: View {
    let colorHex: UInt32
    let symbol: String

    var body: some View {
        HStack {
            Spacer()
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Color(hex: colorHex))
                .frame(width: 80, height: 80)
                .background(Color(hex: colorHex).opacity(0.16), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            Spacer()
        }
    }
}

private struct StylePicker: View {
    @Binding var colorHex: UInt32
    @Binding var symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("КОЛІР").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink2)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                ForEach(CategoryStyle.palette, id: \.self) { hex in
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 40, height: 40)
                        .overlay { if hex == colorHex { Image(systemName: "checkmark").foregroundStyle(.white).bold() } }
                        .onTapGesture { colorHex = hex }
                        .accessibilityAddTraits(.isButton)
                }
            }
            Text("ІКОНКА").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink2)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                ForEach(CategoryStyle.symbols, id: \.self) { name in
                    Image(systemName: name)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(name == symbol ? .white : Theme.ink)
                        .frame(width: 44, height: 44)
                        .background(name == symbol ? Color(hex: colorHex) : Theme.card2,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .onTapGesture { symbol = name }
                        .accessibilityAddTraits(.isButton)
                }
            }
        }
    }
}
