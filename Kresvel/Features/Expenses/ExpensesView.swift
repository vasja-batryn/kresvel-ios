import SwiftUI

struct ExpensesView: View {
    @Bindable var model: ExpensesViewModel
    var onAskAgent: (String) -> Void = { _ in }
    var onAdd: () -> Void = {}
    var onOpen: (Expense) -> Void = { _ in }
    var onOpenArchive: () -> Void = {}
    var onRepeat: (Expense) -> Void = { _ in }

    @State private var isFiltersOpen = false
    @State private var pendingDelete: Expense?
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !isSearchFocused {
                titleRow
            }
            searchRow
            if !isSearchFocused {
                filterChips
            }
            if let error = model.errorMessage {
                OfflineBanner(message: error) { Task { await model.load() } }
            }
            content
        }
        .padding(.top, 8)
        .background(Theme.bg)
        .animation(.snappy, value: isSearchFocused)
        .task(id: model.query) {
            guard (try? await Task.sleep(for: .milliseconds(300))) != nil else { return }
            await model.load()
        }
        .sheet(isPresented: $isFiltersOpen) {
            FiltersSheet(model: model)
                .presentationDetents([.large])
                .presentationCornerRadius(34)
        }
        .confirmationDialog(deleteTitle, isPresented: isDeleteDialogShown, titleVisibility: .visible,
                            presenting: pendingDelete) { expense in
            Button("Видалити", role: .destructive) {
                Task { await model.delete(expense) }
            }
            Button("Скасувати", role: .cancel) {}
        } message: { expense in
            Text(deleteMessage(expense))
        }
    }

    private var titleRow: some View {
        HStack {
            Text("Витрати")
                .font(.system(size: 34, weight: .bold))
                .tracking(-1)
                .foregroundStyle(Theme.ink)
            Spacer()
            Button(action: onOpenArchive) {
                Image(systemName: "archivebox")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
                    .card(radius: 22)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Архів чеків")
            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.accentText)
                    .frame(width: 44, height: 44)
                    .card(radius: 22)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Нова витрата")
        }
        .padding(.horizontal, 20)
    }

    private var searchRow: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Theme.ink2)
                TextField("Магазин, товар або сума", text: $model.search)
                    .focused($isSearchFocused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                if !model.search.isEmpty {
                    Button { model.search = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.ink2)
                    }
                    .buttonStyle(.plain)
                }
            }
            .font(.system(size: 16))
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(Theme.card2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            if isSearchFocused {
                Button("Скасувати") {
                    model.search = ""
                    isSearchFocused = false
                }
                .font(.system(size: 16))
                .foregroundStyle(Theme.accentText)
            }
        }
        .padding(.horizontal, 20)
    }

    private var filterChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if model.categories.isEmpty {
                    FilterChip(title: "Категорія") { isFiltersOpen = true }
                } else {
                    ForEach(ExpenseCategory.ordered.filter { model.categories.contains($0) }) { category in
                        FilterChip(title: category.title, isOn: true, showsClose: true) {
                            model.categories.remove(category)
                        }
                    }
                }
                if let currency = model.currency {
                    FilterChip(title: currency, isOn: true, showsClose: true) { model.currency = nil }
                } else {
                    FilterChip(title: "Валюта") { isFiltersOpen = true }
                }
                FilterChip(title: model.period.chipTitle(), isOn: true) { isFiltersOpen = true }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var content: some View {
        let sections = model.sections
        if sections.isEmpty && model.isLoading {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if sections.isEmpty && model.hasFilters {
            EmptyState(symbol: "magnifyingglass", tint: Theme.ink2, background: Theme.card2,
                       title: "Нічого не знайдено",
                       text: "За цими фільтрами записів немає. Спробуй іншу назву або прибери фільтри.",
                       buttonTitle: "Скинути фільтри", buttonIsPrimary: false) {
                model.resetFilters()
            }
        } else if sections.isEmpty {
            EmptyState(symbol: "calendar.badge.checkmark", tint: Theme.accentText, background: Theme.accentSoft,
                       title: "Тут поки тихо",
                       text: "Жодної витрати за цей період. Коли щось купиш — просто напиши агенту.",
                       buttonTitle: "Написати агенту", buttonSymbol: "bubble.left.fill", buttonIsPrimary: true) {
                onAskAgent("")
            }
        } else {
            list(sections)
        }
    }

    private func list(_ sections: [DaySection]) -> some View {
        List {
            if !model.search.isEmpty {
                Section {
                    Button { onAskAgent("Скільки я витратив у \(model.search)?") } label: {
                        Label("Спитати агента: «скільки я витратив у \(model.search)?»", systemImage: "sparkles")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.ink)
                    }
                    .listRowBackground(Theme.accentSoft)
                } header: {
                    SectionHeader(title: "\(model.resultCount) \(Plural.records(model.resultCount))",
                                  total: model.filteredTotal)
                }
            }

            ForEach(sections) { section in
                Section {
                    ForEach(section.expenses) { expense in
                        Button { onOpen(expense) } label: {
                            ExpenseRow(expense: expense, style: .list)
                                .contentShape(Rectangle())
                        }
                        .expenseContextMenu(expense,
                                            onOpen: { onOpen(expense) },
                                            onRepeat: { onRepeat(expense) },
                                            onAsk: { onAskAgent(ExpenseActions.question(about: expense)) },
                                            onDelete: { pendingDelete = expense })
                        .onAppear {
                            if expense.id == model.expenses.last?.id { Task { await model.loadMore() } }
                        }
                        .listRowInsets(EdgeInsets())
                            .listRowBackground(Theme.card)
                            .listRowSeparatorTint(Theme.line)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button {
                                    pendingDelete = expense
                                } label: {
                                    Label("Видалити", systemImage: "trash.fill")
                                }
                                .tint(Theme.red)
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    onRepeat(expense)
                                } label: {
                                    Label("Ще раз", systemImage: "arrow.clockwise")
                                }
                                .tint(Theme.green)
                            }
                    }
                } header: {
                    SectionHeader(title: DayHeader.title(section.day), total: section.total)
                }
            }

            if model.hasMore || model.isLoadingMore {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .listSectionSpacing(14)
        .contentMargins(.bottom, 110, for: .scrollContent)
        .scrollDismissesKeyboard(.immediately)
        .refreshable { await model.load() }
    }

    private var isDeleteDialogShown: Binding<Bool> {
        Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }

    private var deleteTitle: String {
        guard let e = pendingDelete else { return "" }
        return "Видалити «\([e.item, e.merchant].compactMap { $0 }.joined(separator: " · "))»?"
    }

    private func deleteMessage(_ e: Expense) -> String {
        var parts = [Money.format(e.amount, e.currency)]
        if e.currency != BaseCurrency.code, let base = e.baseAmount { parts[0] += " ≈ " + Money.format(base) }
        parts.append(DayText.short(e.spentOn))
        return parts.joined(separator: " · ") + ". Запис зникне зі звітів."
    }
}

private struct SectionHeader: View {
    let title: String
    let total: Decimal

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(Money.format(total)).monospacedDigit()
        }
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(Theme.ink2)
        .textCase(nil)
    }
}

struct FilterChip: View {
    let title: String
    var isOn = false
    var showsClose = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(title)
                Image(systemName: showsClose ? "xmark" : "chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(isOn ? .white : Theme.ink2)
            }
            .font(.system(size: 14, weight: isOn ? .semibold : .medium))
            .foregroundStyle(isOn ? .white : Theme.ink)
            .padding(.leading, 13)
            .padding(.trailing, 10)
            .frame(height: 34)
            .background(isOn ? Theme.accent : Theme.card, in: Capsule())
            .shadow(color: isOn ? .clear : Theme.shadow, radius: 6, y: 3)
        }
        .buttonStyle(.plain)
    }
}

struct EmptyState: View {
    let symbol: String
    let tint: Color
    let background: Color
    let title: String
    let text: String
    let buttonTitle: String
    var buttonSymbol: String?
    var buttonIsPrimary: Bool
    var action: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 32))
                .foregroundStyle(tint)
                .frame(width: 76, height: 76)
                .background(background, in: Circle())
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.ink)
                .padding(.top, 6)
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(Theme.ink2)
                .multilineTextAlignment(.center)
            Button(action: action) {
                HStack(spacing: 8) {
                    if let buttonSymbol { Image(systemName: buttonSymbol) }
                    Text(buttonTitle)
                }
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(buttonIsPrimary ? .white : Theme.accentText)
                .padding(.horizontal, 22)
                .frame(height: 48)
                .background(buttonIsPrimary ? Theme.accent : Theme.accentSoft,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 10)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 100)
    }
}

#Preview("Світла") {
    ExpensesView(model: ExpensesViewModel(api: nil, expenses: MockData.recent))
}

#Preview("Темна") {
    ExpensesView(model: ExpensesViewModel(api: nil, expenses: MockData.recent))
        .preferredColorScheme(.dark)
}
