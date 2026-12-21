import AVFoundation
import Speech

enum LanguageMode: String, CaseIterable {
    case thai
    case english
    case auto   // run Thai and English together and keep the better result

    var title: String {
        switch self {
        case .thai:    return "Thai (live typing)"
        case .english: return "English (live typing)"
        case .auto:    return "Thai + English (types after you let go)"
        }
    }

    var locales: [Locale] {
        switch self {
        case .thai:    return [Locale(identifier: "th-TH")]
        case .english: return [Locale(identifier: "en-US")]
        case .auto:    return [Locale(identifier: "th-TH"), Locale(identifier: "en-US")]
        }
    }
}

/// One push-to-talk recording. All state is touched on the main queue.
final class SpeechSession {
    private final class Lane {
        let recognizer: SFSpeechRecognizer
        let request = SFSpeechAudioBufferRecognitionRequest()
        var task: SFSpeechRecognitionTask?
        var best: SFSpeechRecognitionResult?
        var done = false
        init(_ recognizer: SFSpeechRecognizer) { self.recognizer = recognizer }
    }

    enum SessionError: Error { case noRecognizer }

    /// Called with the full transcript so far (single-language mode only).
    var onPartial: ((String) -> Void)?
    /// Diagnostics shown in the app's menu.
    var onDebug: ((String) -> Void)?
    /// Word-by-word recogniser confidence for the final text (0 means unknown).
    var onConfidence: (([(String, Float)]) -> Void)?
    private var finalSegments: [SFTranscriptionSegment] = []
    /// Microphone loudness 0...1, delivered on the main queue (drives the ripple).
    var onLevel: ((Float) -> Void)?
    private var bufferCount = 0

    private let engine = AVAudioEngine()
    private var lanes: [Lane] = []
    private var completion: ((String?) -> Void)?
    private var finished = false

    /// True when at least one lane had to use Apple's servers because on-device
    /// recognition isn't available for that language.
    private(set) var usedServer = false

    func start(mode: LanguageMode) throws {
        for locale in mode.locales {
            guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else { continue }
            let lane = Lane(recognizer)
            lane.request.shouldReportPartialResults = true
            lane.request.taskHint = .dictation
            lane.request.addsPunctuation = true
            lane.request.contextualStrings = Vocabulary.shared.contextual
            let preferServer = UserDefaults.standard.bool(forKey: "useServer")
            if recognizer.supportsOnDeviceRecognition && !preferServer {
                lane.request.requiresOnDeviceRecognition = true
            } else {
                usedServer = true
            }
            lane.task = recognizer.recognitionTask(with: lane.request) { [weak self, weak lane] result, error in
                DispatchQueue.main.async {
                    guard let self, let lane else { return }
                    if let result {
                        lane.best = result
                        if self.lanes.count == 1, !self.finished {
                            self.onPartial?(Vocabulary.shared.apply(result.bestTranscription.formattedString))
                        }
                    }
                    if let error { self.onDebug?("recognizer error: \(error.localizedDescription)") }
                    if error != nil || result?.isFinal == true {
                        lane.done = true
                        self.checkFinished()
                    }
                }
            }
            lanes.append(lane)
        }
        guard !lanes.isEmpty else { throw SessionError.noRecognizer }

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        let activeLanes = lanes
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            self?.bufferCount += 1
            if let data = buffer.floatChannelData?[0], buffer.frameLength > 0 {
                var sum: Float = 0
                let n = Int(buffer.frameLength)
                for i in 0..<n { sum += data[i] * data[i] }
                let level = min(1, (sum / Float(n)).squareRoot() * 10)
                DispatchQueue.main.async { self?.onLevel?(level) }
            }
            for lane in activeLanes { lane.request.append(buffer) }
        }
        engine.prepare()
        try engine.start()
        onDebug?("started: \(lanes.count) lane(s), \(usedServer ? "uses Apple servers" : "on-device"), mic \(Int(format.sampleRate)) Hz")
    }

    /// Stop listening and deliver the final text (nil if nothing was recognised).
    func finish(_ completion: @escaping (String?) -> Void) {
        self.completion = completion
        stopAudio()
        lanes.forEach { $0.request.endAudio() }
        // Don't wait forever for the recogniser.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.complete() }
        checkFinished()
    }

    /// Throw the recording away (key tapped too briefly).
    func cancel() {
        finished = true
        completion = nil
        stopAudio()
        lanes.forEach { $0.task?.cancel() }
        lanes = []
    }

    private func stopAudio() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
    }

    private func checkFinished() {
        guard completion != nil, !lanes.isEmpty, lanes.allSatisfy({ $0.done }) else { return }
        complete()
    }

    private func complete() {
        guard !finished, let completion else { return }
        finished = true
        self.completion = nil
        let text = pickBest().map { Vocabulary.shared.apply($0) }
        onConfidence?(finalSegments.map { ($0.substring, $0.confidence) })
        onDebug?("finished: \(bufferCount) audio buffers, text: \(text ?? "none")")
        lanes.forEach { $0.task?.cancel() }
        completion(text)
    }

    /// With two languages running, keep the transcript the recogniser trusts more.
    private func pickBest() -> String? {
        var bestText: String?
        var bestSegments: [SFTranscriptionSegment] = []
        var bestScore = -1.0
        for lane in lanes {
            guard let transcription = lane.best?.bestTranscription else { continue }
            let text = transcription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let segments = transcription.segments
            let confidence = segments.isEmpty
                ? 0.0
                : segments.map { Double($0.confidence) }.reduce(0, +) / Double(segments.count)
            // Small length bonus breaks ties when on-device confidence is reported as 0.
            let score = confidence + min(Double(text.count), 200) / 2000.0
            if score > bestScore {
                bestScore = score
                bestText = text
                bestSegments = segments
            }
        }
        finalSegments = bestSegments
        return bestText
    }
}
