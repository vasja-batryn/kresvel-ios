import AVFoundation
import Speech

nonisolated enum VoiceAccess: Sendable {
    case granted
    case micDenied
    case speechDenied
    case unavailable

    static func request() async -> VoiceAccess {
        guard await AVAudioApplication.requestRecordPermission() else { return .micDenied }
        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard status == .authorized else { return .speechDenied }
        guard SpeechEngine.makeRecognizer()?.isAvailable == true else { return .unavailable }
        return .granted
    }
}

nonisolated final class SpeechEngine: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var file: AVAudioFile?

    static func makeRecognizer() -> SFSpeechRecognizer? {
        SFSpeechRecognizer(locale: Locale(identifier: "uk-UA"))
    }

    func start(writingTo url: URL,
               onText: @escaping @Sendable (String, Bool) -> Void,
               onLevel: @escaping @Sendable (Float) -> Void,
               onError: @escaping @Sendable (Error) -> Void) throws {
        guard let recognizer = Self.makeRecognizer(), recognizer.isAvailable else {
            throw SpeechError.unavailable
        }

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        self.request = request

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        file = try AVAudioFile(forWriting: url, settings: format.settings)

        try input.installAudioTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] readOnly, _ in
            guard let buffer = Self.mutableCopy(of: readOnly) else { return }
            self?.request?.append(buffer)
            try? self?.file?.write(from: buffer)
            onLevel(Self.level(of: buffer))
        }

        task = recognizer.recognitionTask(with: request) { result, error in
            if let result {
                onText(result.bestTranscription.formattedString, result.isFinal)
            } else if let error {
                onError(error)
            }
        }

        engine.prepare()
        try engine.start()
    }

    func stop() {
        tearDownAudio()
        request?.endAudio()
    }

    func cancel() {
        tearDownAudio()
        task?.cancel()
    }

    private func tearDownAudio() {
        if engine.isRunning {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
        file = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private static func mutableCopy(of source: AVReadOnlyAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(source.frameLength)
        guard frames > 0, let copy = AVAudioPCMBuffer(pcmFormat: source.format, frameCapacity: frames) else { return nil }
        copy.frameLength = frames
        source.withUnsafeAudioBufferList { list in
            let from = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
            let to = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
            for (src, dst) in zip(from, to) {
                guard let srcData = src.mData, let dstData = dst.mData else { continue }
                memcpy(dstData, srcData, Int(min(src.mDataByteSize, dst.mDataByteSize)))
            }
        }
        return copy
    }

    private static func level(of buffer: AVAudioPCMBuffer) -> Float {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        let count = Int(buffer.frameLength)
        var sum: Float = 0
        for i in 0..<count { sum += samples[i] * samples[i] }
        let rms = (sum / Float(count)).squareRoot()
        let decibels = 20 * log10(max(rms, 0.000_01))
        return min(max((decibels + 50) / 45, 0), 1)
    }
}

nonisolated enum SpeechError: LocalizedError {
    case unavailable

    var errorDescription: String? {
        "Розпізнавання української зараз недоступне. Перевір інтернет і спробуй ще раз."
    }
}
