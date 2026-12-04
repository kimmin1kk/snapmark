import AVFoundation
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

/// 편집한 영상을 MP4나 GIF로 내보낸다
@available(macOS 26.0, *)
enum Exporter {
    static func export(_ built: BuiltComposition, format: ExportFormat, resolution: ExportResolution,
                       to url: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        try? FileManager.default.removeItem(at: url)
        if format == .gif {
            try await exportGIF(built, resolution: resolution, to: url, progress: progress)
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
