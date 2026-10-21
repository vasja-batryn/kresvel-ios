import SwiftUI

struct ContentView: View {
    @State private var connection = WatchConnection.shared
    @State private var today: Decimal?
    @State private var result: WatchChatResponse?
    @State private var isThinking = false
    @State private var errorMessage: String?
    private let api = WatchAPI()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    if connection.isConfigured {
                        VStack(spacing: 2) {
                            Text("Сьогодні").font(.footnote).foregroundStyle(.secondary)
                            Text(today.map { WatchAPI.format($0, connection.currency) } ?? "—")
                                .font(.system(size: 26, weight: .bold)).monospacedDigit()
                        }
                        TextFieldLink(prompt: Text("«кава 3 євро»")) {
                            Label("Записати", systemImage: "mic.fill").frame(maxWidth: .infinity)
                        } onSubmit: { text in
                            Task { await send(text) }
                        }
                        .tint(.blue)
                        if isThinking { ProgressView() }
                    } else {
                        Image(systemName: "iphone").font(.title2)
                        Text(WatchAPIError.notConfigured.localizedDescription)
                            .font(.footnote).multilineTextAlignment(.center)
                    }
                    if let errorMessage {
                        Text(errorMessage).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center)
                    }
                }
            }
            .navigationTitle("Kresvel")
            .navigationDestination(item: $result) { response in
                ConfirmView(response: response) { Task { await loadToday() } }
            }
        }
        .task(id: connection.serverURL) { await loadToday() }
    }

    private func loadToday() async {
        guard connection.isConfigured else { return }
        do {
            today = try await api.todayTotal()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func send(_ text: String) async {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        isThinking = true
        defer { isThinking = false }
        do {
            result = try await api.chat(text)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ConfirmView: View {
    let response: WatchChatResponse
    var onSaved: () -> Void
    @State private var done: Set<String> = []
    @State private var errorMessage: String?
    @Environment(\.dismiss) private var dismiss
    private let api = WatchAPI()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(response.reply).font(.footnote)
                ForEach(response.pendingActions) { action in
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(lines(action), id: \.self) { line in
                            HStack {
                                Text(line.name).lineLimit(1)
                                Spacer()
                                Text(WatchAPI.format(line.amount, line.currency)).monospacedDigit()
                            }
                            .font(.footnote)
                        }
                        if done.contains(action.id) {
                            Label("Збережено", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        } else {
                            Button("Зберегти") { Task { await confirm(action) } }.tint(.green)
                        }
                    }
                }
                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(.red)
                }
            }
        }
    }

    private func lines(_ action: WatchChatResponse.Action) -> [WatchChatResponse.Line] {
        action.preview.expenses ?? action.preview.incomes ?? []
    }

    private func confirm(_ action: WatchChatResponse.Action) async {
        do {
            try await api.confirm(actionId: action.actionId, conversationId: response.conversationId)
            done.insert(action.id)
            onSaved()
            if done.count == response.pendingActions.count {
                try? await Task.sleep(for: .seconds(1))
                dismiss()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
