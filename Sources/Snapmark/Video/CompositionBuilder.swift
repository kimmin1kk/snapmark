import AVFoundation
import CoreImage
import SnapmarkCore

/// 렌더링 스레드가 읽는 편집 상태. 프레임마다 지금 값을 꺼내 쓴다
final class RenderSettings: @unchecked Sendable {
    private let lock = NSLock()
    private var project: VideoProject
    private var cursor: CursorTrack?

    init(project: VideoProject, cursor: CursorTrack?) {
        self.project = project
        self.cursor = cursor
    }

    func update(project: VideoProject) {
        lock.lock(); defer { lock.unlock() }
        self.project = project
    }

    func snapshot() -> (VideoProject, CursorTrack?) {
        lock.lock(); defer { lock.unlock() }
        return (project, cursor)
    }
}

/// 편집 상태로 만든 재생·내보내기용 묶음
struct BuiltComposition {
    let composition: AVComposition
    let videoComposition: AVVideoComposition
    let audioMix: AVAudioMix?
}

/// 녹화 파일 + 편집 상태 → 잘라 붙이고 속도를 바꾼 컴포지션, 확대·꾸미기를 입히는 비디오 컴포지션, 볼륨
@available(macOS 26.0, *)
enum CompositionBuilder {
    static func build(asset: AVURLAsset, project: VideoProject, settings: RenderSettings) async throws -> BuiltComposition {
        let composition = AVMutableComposition()
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard let sourceVideo = videoTracks.first,
              let video = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw CocoaError(.fileReadCorruptFile) }
        let audios = audioTracks.compactMap { _ in
            composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        }

        let timescale: CMTimeScale = 600
        let assetDuration = try await asset.load(.duration)
        var cursor = CMTime.zero
        for clip in project.clips {
            let start = CMTime(seconds: clip.start, preferredTimescale: timescale)
            var end = CMTime(seconds: clip.end, preferredTimescale: timescale)
            if end > assetDuration { end = assetDuration }
            guard end > start else { continue }
            let range = CMTimeRange(start: start, end: end)
            try video.insertTimeRange(range, of: sourceVideo, at: cursor)
            for (src, dst) in zip(audioTracks, audios) {
                try? dst.insertTimeRange(range, of: src, at: cursor)
            }
            let inserted = CMTimeRange(start: cursor, duration: range.duration)
            var length = range.duration
            if abs(clip.speed - 1) > 0.001 {
                length = CMTimeMultiplyByFloat64(range.duration, multiplier: 1 / clip.speed)
                composition.scaleTimeRange(inserted, toDuration: length)
            }
            cursor = cursor + length
        }

        settings.update(project: project)
        let videoComposition = try await AVVideoComposition(applyingFiltersTo: composition) { params in
            let (project, track) = settings.snapshot()
            let sourceTime = project.sourceTime(atOutput: params.compositionTime.seconds)
            let image = FrameCompositor.render(source: params.sourceImage, renderSize: params.renderSize,
                                               sourceTime: sourceTime, project: project, cursor: track)
            return AVCIImageFilteringResult(resultImage: image)
        }

        let mix = AVMutableAudioMix()
        mix.inputParameters = audios.map { track in
            let p = AVMutableAudioMixInputParameters(track: track)
            p.setVolume(project.muted ? 0 : Float(project.volume), at: .zero)
            return p
        }
        return BuiltComposition(composition: composition, videoComposition: videoComposition, audioMix: audios.isEmpty ? nil : mix)
    }
}
