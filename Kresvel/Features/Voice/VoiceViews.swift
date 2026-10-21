import SwiftUI
import AVFoundation

struct VoiceRecordingView: View {
    let recorder: VoiceRecorder
    var onDone: (VoiceDraft) -> Void
    var onKeyboard: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            header
            Text(statusText)
                .font(.system(size: 15))
                .foregroundStyle(Theme.ink2)
                .padding(.top, 10)

            VoiceWave(levels: recorder.levels)
                .frame(height: 180)
                .padding(.top, 60)

            liveText
                .padding(.horizontal, 28)
                .padding(.top, 40)

            Spacer()
            controls
                .padding(.bottom, 24)
        }
        .background(Theme.bg.ignoresSafeArea())
        .onAppear { recorder.start() }
        .onDisappear { if recorder.phase == .listening { recorder.cancel() } }
    }

    private var statusText: String {
        switch recorder.phase {
        case .finishing: "Дописую останні слова…"
        case .failed(let message): message
        default: "Говори, я слухаю…"
        }
    }

    private var header: some View {
        HStack {
            CircleButton(symbol: "chevron.left") { close() }
            Spacer()
            Text("Голосовий ввід").font(.system(size: 17, weight: .semibold))
            Spacer()
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(VoiceTime.format(recorder.startedAt.map { context.date.timeIntervalSince($0) } ?? 0))
                    .font(.system(size: 15))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink2)
                    .frame(width: 44, alignment: .trailing)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var liveText: some View {
        let words = recorder.text.split(separator: " ")
        let fresh = words.suffix(5).joined(separator: " ")
        let old = words.dropLast(5).joined(separator: " ")
        let oldPart = Text(old.isEmpty ? "" : old + " ").foregroundStyle(Theme.ink3)
        let freshPart = Text(fresh).foregroundStyle(Theme.ink)
        return Text("\(oldPart)\(freshPart)")
            .font(.system(size: 28, weight: .medium))
            .tracking(-0.5)
            .lineSpacing(4)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .top)
            .animation(.easeOut(duration: 0.15), value: recorder.text)
    }

    private var controls: some View {
        HStack(spacing: 34) {
            roundButton("keyboard", label: "Набрати текстом") {
                let text = recorder.text
                recorder.cancel()
                onKeyboard(text)
                dismiss()
            }
            Button { Task { await stop() } } label: {
                Image(systemName: isFailed ? "mic.fill" : "stop.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.white)
                    .frame(width: 88, height: 88)
                    .background(Theme.accent, in: Circle())
                    .shadow(color: Theme.accent.opacity(recorder.phase == .listening ? 0.5 : 0), radius: 18)
                    .symbolEffect(.pulse, isActive: recorder.phase == .listening)
            }
            .buttonStyle(.plain)
            .disabled(recorder.phase == .finishing)
            .accessibilityLabel(isFailed ? "Спробувати ще раз" : "Зупинити")
            roundButton("xmark", label: "Скасувати") { close() }
        }
    }

    private var isFailed: Bool {
        if case .failed = recorder.phase { return true }
        return false
    }

    private func roundButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 22))
                .foregroundStyle(Theme.ink)
                .frame(width: 56, height: 56)
                .card(radius: 28)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func stop() async {
        if isFailed { recorder.start(); return }
        if let draft = await recorder.stop() {
            onDone(draft)
        }
        dismiss()
    }

    private func close() {
        recorder.cancel()
        dismiss()
    }
}

struct VoiceWave: View {
    let levels: [Float]

    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            ForEach(Array(levels.enumerated()), id: \.offset) { index, level in
                Capsule()
                    .fill(Theme.accent.opacity(0.35 + 0.65 * Double(index) / Double(max(levels.count, 1))))
                    .frame(width: 4, height: max(6, CGFloat(level) * 170))
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.linear(duration: 0.08), value: levels)
    }
}

nonisolated enum VoiceTime {
    static func format(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.down))
        return "\(total / 60):" + String(format: "%02d", total % 60)
    }
}

@Observable
final class VoicePlayer {
    @ObservationIgnored private var player: AVAudioPlayer?
    private(set) var isPlaying = false

    var progress: Double {
        guard let player, player.duration > 0 else { return 0 }
        return player.currentTime / player.duration
    }

    func toggle(_ url: URL) {
        if isPlaying { player?.pause(); isPlaying = false; return }
        do {
            if player?.url != url {
                try AVAudioSession.sharedInstance().setCategory(.playback)
                try AVAudioSession.sharedInstance().setActive(true)
                player = try AVAudioPlayer(contentsOf: url)
            }
            player?.play()
            isPlaying = true
        } catch {
            isPlaying = false
        }
    }

    func tick() {
        if isPlaying, player?.isPlaying == false { isPlaying = false }
    }

    func stop() { player?.stop(); player = nil; isPlaying = false }
}

struct VoiceDraftCard: View {
    @Binding var draft: VoiceDraft
    let merchants: [String]
    var onRetry: () -> Void
    var onSend: (String) -> Void
    var onDiscard: () -> Void

    @State private var player = VoicePlayer()
    @FocusState private var isFocused: Bool

    private var suggestion: MerchantSuggestions.Suggestion? {
        MerchantSuggestions.find(in: draft.text, merchants: merchants)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            playerRow
            TextField("Текст повідомлення", text: $draft.text, axis: .vertical)
                .font(.system(size: 18))
                .lineSpacing(3)
                .lineLimit(1...6)
                .focused($isFocused)
                .padding(.horizontal, 2)
            if let suggestion { suggestionRow(suggestion) }
            buttons
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Theme.line))
        .shadow(color: Color(hex: 0x0A143C).opacity(0.18), radius: 20, y: -8)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .onDisappear { player.stop() }
    }

    private var playerRow: some View {
        HStack(spacing: 10) {
            Button { player.toggle(draft.fileURL) } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.accentText)
                    .frame(width: 34, height: 34)
                    .background(Theme.accentSoft, in: Circle())
            }
            .accessibilityLabel(player.isPlaying ? "Пауза" : "Переслухати")

            TimelineView(.animation(paused: !player.isPlaying)) { _ in
                let played = Int(player.progress * Double(draft.bars.count))
                HStack(spacing: 2) {
                    ForEach(Array(draft.bars.enumerated()), id: \.offset) { index, bar in
                        Capsule()
                            .fill(index < played || (!player.isPlaying && played == 0) ? Theme.accentText : Theme.line2)
                            .frame(width: 3, height: max(4, CGFloat(bar) * 24))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 24)
                .onChange(of: player.progress) { player.tick() }
            }

            Text(VoiceTime.format(draft.duration))
                .font(.system(size: 13))
                .monospacedDigit()
                .foregroundStyle(Theme.ink2)
            Button(action: onDiscard) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink2)
                    .frame(width: 28, height: 28)
                    .background(Theme.card2, in: Circle())
            }
            .accessibilityLabel("Видалити запис")
        }
        .buttonStyle(.plain)
    }

    private func suggestionRow(_ suggestion: MerchantSuggestions.Suggestion) -> some View {
        HStack(spacing: 8) {
            Text("Може, замість «\(suggestion.word)»")
                .foregroundStyle(Theme.ink2)
                .lineLimit(1)
            ForEach(Array(suggestion.options.enumerated()), id: \.offset) { index, option in
                Button {
                    draft.text = MerchantSuggestions.replace(suggestion.word, with: option, in: draft.text)
                } label: {
                    Text(option)
                        .fontWeight(index == 0 ? .semibold : .regular)
                        .foregroundStyle(index == 0 ? Theme.accentText : Theme.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(index == 0 ? Theme.accentSoft : Theme.card2, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .font(.system(size: 14))
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            Button(action: onRetry) {
                Label("Ще раз", systemImage: "mic.fill")
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Theme.card2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            let text = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
            Button { onSend(text) } label: {
                HStack(spacing: 6) {
                    Text("Надіслати")
                    Image(systemName: "arrow.up")
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(Theme.accent.opacity(text.isEmpty ? 0.4 : 1),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .disabled(text.isEmpty)
        }
        .font(.system(size: 16, weight: .semibold))
        .buttonStyle(.plain)
    }
}

extension View {
    func microphoneAccessAlert(_ access: Binding<VoiceAccess?>) -> some View {
        let isShown = Binding(get: { access.wrappedValue != nil }, set: { if !$0 { access.wrappedValue = nil } })
        return alert(access.wrappedValue == .unavailable ? "Розпізнавання недоступне" : "Потрібен мікрофон",
                     isPresented: isShown) {
            if access.wrappedValue != .unavailable {
                Button("Відкрити Параметри") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }
            Button(access.wrappedValue == .unavailable ? "Гаразд" : "Не зараз", role: .cancel) {}
        } message: {
            switch access.wrappedValue {
            case .speechDenied:
                Text("Дозволь «Розпізнавання мовлення» в Параметрах, щоб диктувати витрати голосом.")
            case .unavailable:
                Text("Українське розпізнавання зараз не працює. Перевір інтернет або напиши текстом.")
            default:
                Text("Дозволь доступ у Параметрах, щоб диктувати витрати голосом.")
            }
        }
    }
}
