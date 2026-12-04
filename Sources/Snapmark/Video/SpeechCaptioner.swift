import AVFoundation
import Speech
import SnapmarkCore

/// 영상·오디오의 말을 이 맥에서 받아쓴다 (macOS 26 SpeechAnalyzer, 인터넷으로 보내지 않는다).
/// 처음 쓰는 언어는 언어 모델을 한 번 내려받는다
@available(macOS 26.0, *)
enum SpeechCaptioner {
    enum CaptionError: LocalizedError {
        case unavailable, unsupportedLanguage(String), noAudio, notAuthorized
        var errorDescription: String? {
            switch self {
            case .unavailable: return L("이 맥에서는 음성 인식을 쓸 수 없습니다.", "Speech recognition isn't available on this Mac.")
            case .unsupportedLanguage(let id): return L("\(id) 음성 인식은 지원하지 않습니다.", "Speech recognition doesn't support \(id).")
            case .noAudio: return L("받아쓸 소리가 없습니다.", "There's no audio to transcribe.")
            case .notAuthorized: return L("음성 인식 권한이 없습니다. 시스템 설정 → 개인정보 보호 및 보안 → 음성 인식에서 Snapmark를 켜 주세요.",
                                          "Speech recognition isn't allowed. Turn on Snapmark in System Settings → Privacy & Security → Speech Recognition.")
            }
        }
    }

    /// url의 소리를 받아써 단어(조각)마다 원본 시간과 함께 돌려준다
    static func words(from url: URL, locale: Locale, status: @escaping @MainActor (String) -> Void) async throws -> [SpokenWord] {
        guard SpeechTranscriber.isAvailable else { throw CaptionError.unavailable }
        // 권한이 없으면 결과가 오류 없이 비어서 온다. 먼저 묻는다
        let auth = await withCheckedContinuation { (c: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
        }
        guard auth == .authorized else { throw CaptionError.notAuthorized }
        guard let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            throw CaptionError.unsupportedLanguage(locale.identifier)
        }
        let transcriber = SpeechTranscriber(locale: supported, transcriptionOptions: [], reportingOptions: [],
                                            attributeOptions: [.audioTimeRange])
        // 언어를 예약해 두어야 모델이 설치된 채로 유지된다
        _ = try? await AssetInventory.reserve(locale: supported)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            await status(L("음성 인식 모델 내려받는 중…", "Downloading the speech model…"))
            try await request.downloadAndInstall()
        }
        await status(L("받아쓰는 중…", "Transcribing…"))

        // 영상 파일은 소리만 뽑아서 넘긴다 (AVAudioFile은 오디오 파일만 읽는다)
        let (audioURL, temporary) = try await audioOnly(url)
        defer { if temporary { try? FileManager.default.removeItem(at: audioURL) } }
        let file = try AVAudioFile(forReading: audioURL)

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let collector = Task { () throws -> [SpokenWord] in
            var words: [SpokenWord] = []
            for try await result in transcriber.results {
                words.append(contentsOf: Self.words(in: result))
            }
            return words
        }
        // 파일을 그대로 넘기면 형식이 안 맞을 때 결과가 비어서 온다. 분석기가 원하는 형식으로 바꿔 버퍼로 넣는다
        let target = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) ?? file.processingFormat
        try await analyzer.prepareToAnalyze(in: target)
        let input = try converted(file, to: target)
        if let last = try await analyzer.analyzeSequence(input) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        let words = try await collector.value
        if !words.isEmpty { return words }
        // 이 맥(macOS 27.2)에서 시험해 보니 SpeechTranscriber가 오류 없이 최종 결과를 하나도 주지 않았다.
        // 그럴 때는 기기 안 SFSpeechRecognizer로 다시 받아쓴다
        return try await legacyWords(from: audioURL, locale: supported)
    }

    /// SFSpeechRecognizer(기기 안에서만)로 받아쓴다. 단어마다 시간이 붙어 온다
    private static func legacyWords(from url: URL, locale: Locale) async throws -> [SpokenWord] {
        // 기기 안 인식을 못 하는 언어는 소리를 서버로 보내야 해서 쓰지 않는다 (소리는 맥 밖으로 나가지 않는다)
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            throw CaptionError.unsupportedLanguage(locale.identifier)
        }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = true
        request.addsPunctuation = true
        request.shouldReportPartialResults = false
        return try await withCheckedThrowingContinuation { continuation in
            var done = false
            recognizer.recognitionTask(with: request) { result, error in
                guard !done else { return }
                if let error {
                    done = true
                    continuation.resume(throwing: error)
                } else if let result, result.isFinal {
                    done = true
                    let words = result.bestTranscription.segments.map { seg in
                        SpokenWord(text: " " + seg.substring, start: seg.timestamp, end: seg.timestamp + seg.duration)
                    }
                    continuation.resume(returning: words)
                }
            }
        }
    }

    /// 오디오 파일 전체를 target 형식 버퍼로 바꿔 분석기 입력으로 (시작 시간을 붙여 원본 시간이 유지되게)
    private static func converted(_ file: AVAudioFile, to target: AVAudioFormat) throws -> AsyncStream<AnalyzerInput> {
        let source = file.processingFormat
        guard let converter = AVAudioConverter(from: source, to: target) else { throw CaptionError.noAudio }
        let chunk: AVAudioFrameCount = 32_768
        var inputs: [AnalyzerInput] = []
        var outFrames: AVAudioFramePosition = 0
        var finished = false
        while !finished {
            let capacity = AVAudioFrameCount(Double(chunk) * target.sampleRate / source.sampleRate) + 1024
            guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { break }
            var error: NSError?
            let status = converter.convert(to: out, error: &error) { _, inputStatus in
                guard let buffer = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: chunk),
                      (try? file.read(into: buffer, frameCount: chunk)) != nil, buffer.frameLength > 0 else {
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                inputStatus.pointee = .haveData
                return buffer
            }
            if let error { throw error }
            if out.frameLength > 0 {
                let start = CMTime(value: CMTimeValue(outFrames), timescale: CMTimeScale(target.sampleRate))
                inputs.append(AnalyzerInput(buffer: out, bufferStartTime: start))
                outFrames += AVAudioFramePosition(out.frameLength)
            }
            finished = status == .endOfStream || status == .error || out.frameLength == 0
        }
        return AsyncStream { continuation in
            for input in inputs { continuation.yield(input) }
            continuation.finish()
        }
    }

    /// 결과 하나를 단어 조각으로. 단어 시간이 없으면 결과 구간에 글자 수 비율로 나눠 놓는다
    private static func words(in result: SpeechTranscriber.Result) -> [SpokenWord] {
        var timed: [SpokenWord] = []
        var untimed = ""
        for run in result.text.runs {
            let piece = String(result.text[run.range].characters)
            if let range = run.audioTimeRange, range.duration.seconds > 0 {
                timed.append(SpokenWord(text: untimed + piece, start: range.start.seconds, end: range.end.seconds))
                untimed = ""
            } else if var last = timed.popLast() {
                last.text += piece
                timed.append(last)
            } else {
                untimed += piece
            }
        }
        if !timed.isEmpty { return timed }
        // 단어 시간이 하나도 없는 결과: 띄어쓰기로 나눠 구간에 고르게 놓는다
        let text = String(result.text.characters)
        let pieces = text.split(separator: " ", omittingEmptySubsequences: true).map { " " + $0 }
        let start = result.range.start.seconds, total = max(result.range.duration.seconds, 0.1)
        let chars = Double(max(1, pieces.reduce(0) { $0 + $1.count }))
        var t = start
        return pieces.map { p in
            let d = total * Double(p.count) / chars
            defer { t += d }
            return SpokenWord(text: p, start: t, end: t + d)
        }
    }

    /// 소리만 담긴 m4a. 이미 오디오 파일이면 그대로
    private static func audioOnly(_ url: URL) async throws -> (URL, Bool) {
        let asset = AVURLAsset(url: url)
        guard !(try await asset.loadTracks(withMediaType: .audio)).isEmpty else { throw CaptionError.noAudio }
        if (try await asset.loadTracks(withMediaType: .video)).isEmpty { return (url, false) }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("snapmark-captions-\(UUID().uuidString).m4a")
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else { throw CaptionError.noAudio }
        try await session.export(to: out, as: .m4a)
        return (out, true)
    }

    // MARK: - 프로젝트에 넣기

    /// 받아쓸 미디어마다 소리 파일: 따로 녹음한 마이크가 있으면 그것, 없으면 미디어의 소리
    static func sources(in project: VideoProject, folder: URL) -> [(asset: UUID, url: URL)] {
        var seen = Set<UUID>()
        return project.clips.compactMap { clip in
            guard !seen.contains(clip.assetID), let a = project.asset(clip.assetID), a.kind == .video else { return nil }
            seen.insert(a.id)
            if let mic = a.micURL(relativeTo: folder), FileManager.default.fileExists(atPath: mic.path) { return (a.id, mic) }
            return a.hasAudio ? (a.id, a.url(relativeTo: folder)) : nil
        }
    }

    /// 프로젝트의 말을 받아써 미디어 원본 시간의 자막 줄로 (편집 상태와 상관없어서, 받아쓰는 동안 편집해도 된다)
    static func lines(for project: VideoProject, folder: URL, locale: Locale,
                      status: @escaping @MainActor (String) -> Void) async throws -> [(asset: UUID, lines: [SpokenWord])] {
        let sources = sources(in: project, folder: folder)
        guard !sources.isEmpty else { throw CaptionError.noAudio }
        var out: [(UUID, [SpokenWord])] = []
        for source in sources {
            out.append((source.asset, Captions.lines(from: try await words(from: source.url, locale: locale, status: status))))
        }
        return out
    }

    /// 자막 줄을 지금 타임라인에 맞춰 넣는다 (예전 자동 자막은 바꾸고, 직접 넣은 텍스트는 그대로)
    static func apply(_ lines: [(asset: UUID, lines: [SpokenWord])], to project: inout VideoProject) {
        let captions = lines.flatMap { Captions.overlays(for: $0.lines, asset: $0.asset, in: project) }
        project.texts = project.texts.filter { !$0.isAutoCaption } + captions
    }

    /// 자막 언어 설정 (기본은 앱 화면 언어)
    static var language: String {
        get { UserDefaults.standard.string(forKey: "captionLanguage") ?? (AppLanguage.isKorean ? "ko-KR" : "en-US") }
        set { UserDefaults.standard.set(newValue, forKey: "captionLanguage") }
    }
    static let languages: [(id: String, name: String)] = [
        ("ko-KR", "한국어"), ("en-US", "English (US)"), ("en-GB", "English (UK)"), ("ja-JP", "日本語"), ("zh-CN", "中文 (简体)"),
    ]
}
