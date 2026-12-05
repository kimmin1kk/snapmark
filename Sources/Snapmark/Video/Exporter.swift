import AVFoundation
import SnapmarkCore
import ImageIO
import UniformTypeIdentifiers

enum ExportFormat: String, CaseIterable, Identifiable {
    case h264, hevc, gif
    var id: String { rawValue }
    var title: String {
        switch self {
        case .h264: return L("MP4 (H.264, 어디서나 재생)", "MP4 (H.264, plays anywhere)")
        case .hevc: return L("MP4 (HEVC, 용량 작음)", "MP4 (HEVC, smaller)")
        case .gif: return "GIF"
        }
    }
    var fileExtension: String { self == .gif ? "gif" : "mp4" }
}

enum ExportResolution: String, CaseIterable, Identifiable {
    case original, p1080, p720
    var id: String { rawValue }
    var title: String {
        switch self {
        case .original: return L("원본", "Original")
        case .p1080: return "1080p"
        case .p720: return "720p"
        }
    }

    /// 캔버스 짧은 변 길이 (원본이면 nil). 9:16이면 가로가 1080·720이 된다
    var shortSide: CGFloat? {
        switch self {
        case .original: return nil
        case .p1080: return 1080
        case .p720: return 720
        }
    }
}

/// 어디에 올릴지에 맞춘 내보내기 설정 묶음. 화면 비율이 nil이면 프로젝트 비율을 그대로 둔다
enum ExportPreset: String, CaseIterable, Identifiable {
    case youtube, shorts, messenger, gif
    var id: String { rawValue }

    var title: String {
        switch self {
        case .youtube: return L("유튜브 (16:9, 1080p)", "YouTube (16:9, 1080p)")
        case .shorts: return L("쇼츠·릴스·틱톡 (9:16, 1080p)", "Shorts, Reels, TikTok (9:16, 1080p)")
        case .messenger: return L("메신저·메일 (720p, 가볍게)", "Messenger, email (720p, light)")
        case .gif: return L("GIF (README·이슈, 720)", "GIF (README, issues, 720)")
        }
    }

    var aspect: AspectRatio? {
        switch self {
        case .youtube: return .landscape16x9
        case .shorts: return .portrait9x16
        case .messenger, .gif: return nil
        }
    }

    var format: ExportFormat { self == .gif ? .gif : .h264 }

    /// 화질을 한 칸 낮춰 가볍게 내보낼지
    var light: Bool { self == .messenger }

    var resolution: ExportResolution {
        switch self {
        case .youtube, .shorts: return .p1080
        case .messenger, .gif: return .p720
        }
    }

    /// 지금 설정이 맞아떨어지는 프리셋 (없으면 직접 고른 설정)
    static func matching(format: ExportFormat, resolution: ExportResolution, aspect: AspectRatio) -> ExportPreset? {
        allCases.first { $0.format == format && $0.resolution == resolution && ($0.aspect == nil || $0.aspect == aspect) }
    }
}

/// 편집한 영상을 MP4나 GIF로 내보낸다
@available(macOS 26.0, *)
enum Exporter {
    /// light면 화질 단계를 한 칸 낮춰 파일을 가볍게 한다 (메신저·메일용)
    static func export(_ built: BuiltComposition, format: ExportFormat, resolution: ExportResolution, light: Bool = false,
                       to url: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        try? FileManager.default.removeItem(at: url)
        if format == .gif {
            try await exportGIF(built, resolution: resolution, to: url, progress: progress)
            return
        }
        if light, format == .h264 {
            try await exportLight(built, to: url, progress: progress)
            return
        }
        // 해상도는 합성할 때 캔버스 크기로 이미 정했으니 화질 프리셋만 고른다
        let preset = format == .hevc ? AVAssetExportPresetHEVCHighestQuality : AVAssetExportPresetHighestQuality
        guard let session = AVAssetExportSession(asset: built.composition, presetName: preset) else {
            throw CocoaError(.fileWriteUnknown)
        }
        session.videoComposition = built.videoComposition
        session.audioMix = built.audioMix
        session.audioTimePitchAlgorithm = .spectral
        // 재생 정보(moov)를 파일 앞에 둔다: 웹·메신저에서 다 받기 전에 미리보기·재생이 된다
        session.shouldOptimizeForNetworkUse = true
        let watcher = Task {
            for await state in session.states(updateInterval: 0.2) {
                if case .exporting(let p) = state { progress(p.fractionCompleted) }
            }
        }
        defer { watcher.cancel() }
        try await session.export(to: url, as: .mp4)
        progress(1)
    }

    /// 해상도는 그대로 두고 비트레이트를 낮춰 H.264로 쓴다 (메신저·메일용).
    /// 내보내기 세션의 낮은 화질 단계는 해상도까지 480p로 줄여 버려서 직접 인코딩한다
    private static func exportLight(_ built: BuiltComposition, to url: URL,
                                    progress: @escaping @Sendable (Double) -> Void) async throws {
        let asset = built.composition
        let duration = max(asset.duration.seconds, 0.1)
        let size = built.renderSize
        // 픽셀 수에 비례: 720p(1280×720)에서 약 2.2Mbps
        let bitrate = Int(size.width * size.height * 2.4)

        let reader = try AVAssetReader(asset: asset)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true

        let videoOut = AVAssetReaderVideoCompositionOutput(
            videoTracks: try await asset.loadTracks(withMediaType: .video),
            videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        videoOut.videoComposition = built.videoComposition
        let videoIn = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitrate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            ],
        ])
        let videoSource = reader.outputProvider(for: videoOut)
        let videoSink = writer.inputReceiver(for: videoIn)

        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        var audio: (AVAssetReaderOutput.Provider<CMReadySampleBuffer<CMSampleBuffer.DynamicContent>>, AVAssetWriterInput.SampleBufferReceiver)?
        if !audioTracks.isEmpty {
            let audioOut = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: [AVFormatIDKey: kAudioFormatLinearPCM])
            audioOut.audioMix = built.audioMix
            audioOut.audioTimePitchAlgorithm = .spectral
            let audioIn = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVNumberOfChannelsKey: 2,
                AVSampleRateKey: 48_000,
                AVEncoderBitRateKey: 128_000,
            ])
            audio = (reader.outputProvider(for: audioOut), writer.inputReceiver(for: audioIn))
        }

        try reader.start()
        try writer.start()
        writer.startSession(atSourceTime: .zero)
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                while let sample = try await videoSource.next() {
                    try await videoSink.append(sample)
                    progress(min(sample.presentationTimeStamp.seconds / duration, 0.99))
                }
                videoSink.finish()
            }
            if let (source, sink) = audio {
                group.addTask {
                    while let sample = try await source.next() { try await sink.append(sample) }
                    sink.finish()
                }
            }
            try await group.waitForAll()
        }
        await writer.finishWriting()
        if writer.status == .failed { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        progress(1)
    }

    /// 초당 15장, 긴 변 최대 960px(720p는 720, 1080p는 1080)로 GIF를 만든다
    private static func exportGIF(_ built: BuiltComposition, resolution: ExportResolution,
                                  to url: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        let fps = 15.0
        let duration = built.composition.duration.seconds
        let times = stride(from: 0.0, to: max(duration, 0.1), by: 1 / fps).map { CMTime(seconds: $0, preferredTimescale: 600) }

        let generator = AVAssetImageGenerator(asset: built.composition)
        generator.videoComposition = built.videoComposition
        let width: CGFloat = resolution == .p1080 ? 1080 : (resolution == .p720 ? 720 : 960)
        generator.maximumSize = CGSize(width: width, height: width)
        let tolerance = CMTime(seconds: 0.5 / fps, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, times.count, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationSetProperties(dest, [
            kCGImagePropertyGIFDictionary as String: [kCGImagePropertyGIFLoopCount as String: 0],
        ] as CFDictionary)
        let frameProps = [
            kCGImagePropertyGIFDictionary as String: [kCGImagePropertyGIFDelayTime as String: 1 / fps],
        ] as CFDictionary

        var done = 0
        for await result in generator.images(for: times) {
            if let image = try? result.image { CGImageDestinationAddImage(dest, image, frameProps) }
            done += 1
            progress(Double(done) / Double(times.count))
        }
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
    }
}
