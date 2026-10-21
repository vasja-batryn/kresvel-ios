import SwiftUI

struct RulesView: View {
    @State private var rules: [RuleDTO] = []
    @State private var draft = ""
    @State private var errorMessage: String?
    @State private var isLoading = true
    @FocusState private var isFocused: Bool
    private let api = APIClient()

    private static let examples = ["Bolt і Uber — завжди transport", "«Крони» — це CZK",
                                   "Кава в Starbucks — restaurants", "Rohlik — це продукти, магазин Rohlik.cz"]

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("Нове правило", text: $draft, axis: .vertical)
                        .lineLimit(1...3)
                        .focused($isFocused)
                        .submitLabel(.done)
                        .onSubmit { Task { await add() } }
                    Button { Task { await add() } } label: {
                        Image(systemName: "plus.circle.fill").font(.system(size: 24))
                    }
                    .disabled(draft.trimmingCharacters(in: .whitespaces).count < 3)
                }
            } footer: {
                Text("Агент читає ці правила перед кожною відповіддю. Пиши коротко, як другу.")
            }

            if rules.isEmpty && !isLoading {
                Section("Приклади — торкнись, щоб узяти") {
                    ForEach(Self.examples, id: \.self) { example in
                        Button(example) { draft = example; isFocused = true }
                            .foregroundStyle(Theme.ink2)
                    }
                }
            } else {
                Section("\(rules.count) з 30") {
                    ForEach(rules) { rule in
                        Text(rule.text).foregroundStyle(Theme.ink)
                    }
                    .onDelete { offsets in Task { await delete(at: offsets) } }
                }
            }

            if let errorMessage {
                Text(errorMessage).foregroundStyle(Theme.redText).font(.system(size: 14))
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Мої правила")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .overlay { if isLoading { ProgressView() } }
        .task { await load() }
    }

    private func load() async {
        defer { isLoading = false }
        do {
            rules = try await api.rules()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func add() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 3 else { return }
        do {
            rules.append(try await api.addRule(text))
            draft = ""
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(at offsets: IndexSet) async {
        let removed = offsets.map { rules[$0] }
        rules.remove(atOffsets: offsets)
        for rule in removed {
            do {
                try await api.deleteRule(id: rule.id)
            } catch {
                rules.append(rule)
                errorMessage = error.localizedDescription
            }
        }
    }
}
