import SwiftUI

struct ChatView: View {
    @State var model: ChatViewModel
    var onCamera: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isInputFocused: Bool
    @State private var recorder = VoiceRecorder()
    @State private var isRecording = false
    @State private var voiceDraft: VoiceDraft?
    @State private var deniedAccess: VoiceAccess?
    @State private var merchants: [String] = []
    @State private var openedExpense: Expense?

    var body: some View {
        VStack(spacing: 0) {
            header
            messagesList
            if let draft = voiceDraft {
                VoiceDraftCard(draft: Binding(get: { voiceDraft ?? draft }, set: { voiceDraft = $0 }),
                               merchants: merchants,
                               onRetry: { Task { await startVoice() } },
                               onSend: sendVoice,
                               onDiscard: { voiceDraft = nil })
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                inputBar
            }
        }
        .animation(.snappy, value: voiceDraft == nil)
        .background(Theme.bg.ignoresSafeArea())
        .fullScreenCover(isPresented: $isRecording) {
            VoiceRecordingView(recorder: recorder,
                               onDone: { voiceDraft = $0 },
                               onKeyboard: { text in
                                   voiceDraft = nil
                                   if !text.isEmpty { model.input = text }
                                   isInputFocused = true
                               })
        }
        .microphoneAccessAlert($deniedAccess)
        .sheet(item: $openedExpense) { expense in
            NavigationStack {
                ExpenseDetailView(expense: expense, api: APIClient())
            }
        }
        .task { merchants = await model.knownMerchants() }
    }

    private var header: some View {
        HStack {
            CircleButton(symbol: "chevron.left") { dismiss() }
            Spacer()
            HStack(spacing: 10) {
                AgentAvatar(size: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Агент")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text(model.isThinking ? "думає…" : model.isOffline ? "немає зв'язку" : "онлайн")
                        .font(.system(size: 12, weight: model.isOffline ? .medium : .regular))
                        .foregroundStyle(model.isOffline && !model.isThinking ? Theme.warn : Theme.ink2)
                }
            }
            Spacer()
            Menu {
                Button { model.startNewConversation() } label: {
                    Label("Нова розмова", systemImage: "square.and.pencil")
                }
                Button(action: onCamera) { Label("Фото чека", systemImage: "camera") }
                Button { model.showHelp() } label: { Label("Що вміє агент", systemImage: "questionmark.circle") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
                    .card(radius: 22)
            }
            .accessibilityLabel("Ще")
        }
        .padding(.horizontal, 16)
        .frame(height: 60)
    }

    private var messagesList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(model.messages) { message in
                        row(for: message)
                            .id(message.id)
                    }
                    if let since = model.thinkingSince {
                        ThinkingBubble(since: since, onStop: model.stopThinking)
                            .id("thinking")
                    } else if model.isOffline {
                        Label("Сервер не відповідає. Натисни «Повторити», коли він запрацює.", systemImage: "icloud.slash")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Theme.warnSoft, in: Capsule())
                            .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom)
            .onChange(of: model.messages.count) {
                guard let lastID = model.messages.last?.id else { return }
                withAnimation { proxy.scrollTo(lastID, anchor: .bottom) }
            }
        }
    }

    @ViewBuilder
    private func row(for message: ChatMessage) -> some View {
        switch message.kind {
        case .timestamp(let text):
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.ink2)
                .padding(.vertical, 4)

        case .user(let text, let failed):
            if failed {
                VStack(alignment: .trailing, spacing: 6) {
                    UserBubble(text: text).opacity(0.55)
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.circle.fill")
                        Text("Не надіслано ·")
                        Button("Повторити") { model.retry(message.id) }
                            .fontWeight(.semibold)
                            .foregroundStyle(Theme.accentText)
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.redText)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                UserBubble(text: text)
            }

        case .agent(let text):
            AgentBubble { Text(text) }

        case .report(let report):
            ReportBubble(report: report)

        case .choices(let options, let selected):
            ChoiceChips(options: options, selected: selected) { option in
                model.choose(option, in: message.id)
            }

        case .action(let action):
            ActionCard(action: action,
                       onConfirm: { model.confirm(action.id) },
                       onCancel: { model.cancel(action.id) },
                       onRefresh: { model.refresh(action.id) },
                       onOpen: { id in Task { openedExpense = await model.loadExpense(id: id) } })
                .padding(.leading, 34)

        case .afford(let afford):
            AffordCard(afford: afford)
                .padding(.leading, 34)

        case .card(let card):
            LoyaltyCardTile(card: card)
                .padding(.leading, 34)
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            CircleButton(symbol: "camera", action: onCamera)

            TextField("Напиши як другу…", text: $model.input, axis: .vertical)
                .font(.system(size: 16))
                .lineLimit(1...5)
                .focused($isInputFocused)
                .submitLabel(.send)
                .onSubmit { model.send() }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .frame(minHeight: 44)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.line))

            let hasText = !model.input.trimmingCharacters(in: .whitespaces).isEmpty
            Button {
                if hasText { model.send() } else { Task { await startVoice() } }
            } label: {
                Image(systemName: hasText ? "arrow.up" : "mic.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Theme.accent, in: Circle())
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(hasText ? "Надіслати" : "Голосовий ввід")
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(Theme.bg)
    }
}

extension ChatView {
    func startVoice() async {
        isInputFocused = false
        let access = await VoiceAccess.request()
        if access == .granted {
            isRecording = true
        } else {
            deniedAccess = access
        }
    }

    func sendVoice(_ text: String) {
        model.input = text
        model.send()
        voiceDraft = nil
    }
}

struct CircleButton: View {
    let symbol: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .card(radius: 22)
        }
        .buttonStyle(.plain)
    }
}

struct AgentAvatar: View {
    var size: CGFloat = 26

    var body: some View {
        Image("AgentIcon")
            .resizable()
            .scaledToFill()
            .frame(width: size * 1.4, height: size * 1.4)
            .frame(width: size, height: size)
            .clipShape(Circle())
            .background(Color(hex: 0x050814), in: Circle())
    }
}

#Preview("Світла") {
    ChatView(model: .demo)
}

#Preview("Темна") {
    ChatView(model: .demo)
        .preferredColorScheme(.dark)
}
