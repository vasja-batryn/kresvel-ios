import Foundation
import Observation

struct VoiceDraft: Equatable {
    var text: String
    let fileURL: URL
    let duration: TimeInterval
    let bars: [Float]
}

@Observable
final class VoiceRecorder {
    enum Phase: Equatable { case idle, listening, finishing, failed(String) }

    private(set) var phase: Phase = .idle
    private(set) var text = ""
    private(set) var levels: [Float] = []
    private(set) var startedAt: Date?

    @ObservationIgnored private var engine = SpeechEngine()
    @ObservationIgnored private var allLevels: [Float] = []
    @ObservationIgnored private var fileURL: URL?
    @ObservationIgnored private var finish: CheckedContinuation<Void, Never>?

    static let liveBars = 40

    func start() {
        text = ""
        levels = Array(repeating: 0, count: Self.liveBars)
        allLevels = []
        engine = SpeechEngine()
        let url = FileManager.default.temporaryDirectory.appending(path: "voice-\(UUID().uuidString).caf")
        fileURL = url
        do {
            try engine.start(
                writingTo: url,
                onText: { [weak self] text, isFinal in
                    Task { @MainActor [self] in self?.received(text, isFinal: isFinal) }
                },
                onLevel: { [weak self] level in
                    Task { @MainActor [self] in self?.addLevel(level) }
                },
                onError: { [weak self] error in
                    Task { @MainActor [self] in self?.failed(error) }
                })
            startedAt = .now
            phase = .listening
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func stop() async -> VoiceDraft? {
        guard phase == .listening, let fileURL, let startedAt else { return nil }
        let duration = Date.now.timeIntervalSince(startedAt)
        phase = .finishing
        engine.stop()
        await withCheckedContinuation { continuation in
            finish = continuation
            Task {
                try? await Task.sleep(for: .seconds(2))
                self.resumeFinish()
            }
        }
        phase = .idle
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        return VoiceDraft(text: cleaned, fileURL: fileURL, duration: duration, bars: Self.bars(from: allLevels, count: 28))
    }

    func cancel() {
        engine.cancel()
        phase = .idle
        resumeFinish()
    }

    private func received(_ newText: String, isFinal: Bool) {
        text = newText
        if isFinal { resumeFinish() }
    }

    private func addLevel(_ level: Float) {
        guard phase == .listening else { return }
        allLevels.append(level)
        levels.append(level)
        if levels.count > Self.liveBars { levels.removeFirst(levels.count - Self.liveBars) }
    }

    private func failed(_ error: Error) {
        if phase == .finishing { resumeFinish(); return }
        guard phase == .listening else { return }
        if text.isEmpty {
            engine.cancel()
            phase = .failed("Не вдалось розпізнати. Перевір інтернет і спробуй ще раз.")
        }
    }

    private func resumeFinish() {
        finish?.resume()
        finish = nil
    }

    static func bars(from levels: [Float], count: Int) -> [Float] {
        guard !levels.isEmpty else { return Array(repeating: 0.2, count: count) }
        let chunk = max(1, levels.count / count)
        return (0..<count).map { index in
            let start = index * chunk
            guard start < levels.count else { return 0.15 }
            let slice = levels[start..<min(start + chunk, levels.count)]
            return max(slice.max() ?? 0, 0.15)
        }
    }
}
