import AVFoundation
import AppKit
import CoreImage
import SnapmarkCore

/// 렌더링 스레드가 읽는 편집 상태. 프레임마다 지금 값을 꺼내 쓴다
final class RenderSettings: @unchecked Sendable {
    private let lock = NSLock()
    private var project: VideoProject
    private var images: [UUID: CIImage]
    private var cursors: [UUID: CursorTrack]

    init(project: VideoProject, images: [UUID: CIImage] = [:], cursors: [UUID: CursorTrack] = [:]) {
        self.project = project
        self.images = images
        self.cursors = cursors
    }

    func update(project: VideoProject) {
        lock.lock(); defer { lock.unlock() }
        self.project = project
    }

    func update(images: [UUID: CIImage], cursors: [UUID: CursorTrack]) {
        lock.lock(); defer { lock.unlock() }
        self.images = images
        self.cursors = cursors
    }

    func snapshot() -> (VideoProject, [UUID: CIImage], [UUID: CursorTrack]) {
        lock.lock(); defer { lock.unlock() }
        return (project, images, cursors)
    }
}

/// 합성기에 넘기는 지시: 영상 트랙 ID와 편집 상태
@available(macOS 26.0, *)
final class SnapInstruction: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    let timeRange: CMTimeRange
    let enablePostProcessing = false
    let containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID = kCMPersistentTrackID_Invalid
    let videoTrackID: CMPersistentTrackID?
    let settings: RenderSettings

    init(timeRange: CMTimeRange, videoTrackID: CMPersistentTrackID?, settings: RenderSettings) {
        self.timeRange = timeRange
        self.videoTrackID = videoTrackID
        self.requiredSourceTrackIDs = videoTrackID.map { [NSNumber(value: $0)] }
        self.settings = settings
    }
}

/// 직접 만든 합성기: 영상 트랙 프레임 + 이미지 + 텍스트 + 꾸미기를 원하는 캔버스 크기로 그린다
/// (화면 비율을 바꾸려면 출력 크기를 직접 정해야 해서 Core Image 필터 방식 대신 이것을 쓴다)
@available(macOS 26.0, *)
final class SnapCompositor: NSObject, AVVideoCompositing, @unchecked Sendable {
    private static let context = CIContext(options: [.cacheIntermediates: false])
    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let attributes: [String: any Sendable] = [
        kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
        kCVPixelBufferMetalCompatibilityKey as String: true,
    ]

    var sourcePixelBufferAttributes: [String: any Sendable]? { Self.attributes }
    var requiredPixelBufferAttributesForRenderContext: [String: any Sendable] { Self.attributes }

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        guard let instruction = request.videoCompositionInstruction as? SnapInstruction else {
            request.finish(with: CocoaError(.featureUnsupported))
            return
        }
        var frame: CIImage?
        if let id = instruction.videoTrackID, let buffer = request.sourceReadOnlyPixelBuffer(byTrackID: id) {
            frame = buffer.withUnsafeBuffer { CIImage(cvPixelBuffer: $0) }
        }
        let (project, images, cursors) = instruction.settings.snapshot()
        let size = request.renderContext.size
        let image = FrameCompositor.render(outputTime: request.compositionTime.seconds, canvas: size, project: project,
                                           inputs: FrameInputs(mainFrame: frame, images: images, cursors: cursors))
        do {
            let output = try request.renderContext.makeMutablePixelBuffer()
            output.withUnsafeBuffer { buffer in
                Self.context.render(image, to: buffer, bounds: CGRect(origin: .zero, size: size), colorSpace: Self.colorSpace)
            }
            request.finish(withComposedPixelBuffer: CVReadOnlyPixelBuffer(output))
        } catch {
            request.finish(with: error)
        }
    }

    func cancelAllPendingVideoCompositionRequests() {}
}

/// 편집 상태로 만든 재생·내보내기용 묶음
struct BuiltComposition {
    let composition: AVComposition
    let videoComposition: AVVideoComposition
    let audioMix: AVAudioMix?
    let renderSize: CGSize
}

/// 편집 상태 → 영상 트랙(여러 파일을 잘라 붙이고 속도 조절), 오디오 트랙(클립 소리 + 배경음악), 합성기, 볼륨
@available(macOS 26.0, *)
enum CompositionBuilder {
    /// shortSide를 주면 캔버스를 그 짧은 변 길이로 줄이거나 키운다 (내보내기 해상도)
    static func build(project: VideoProject, folder: URL, settings: RenderSettings, shortSide: CGFloat? = nil) async throws -> BuiltComposition {
        let composition = AVMutableComposition()
        let timescale: CMTimeScale = 600
        func time(_ s: Double) -> CMTime { CMTime(seconds: s, preferredTimescale: timescale) }

        // 미디어 파일 열기 (같은 파일은 한 번만)
        var opened: [UUID: AVURLAsset] = [:]
        func avAsset(_ a: MediaAsset) -> AVURLAsset {
            if let x = opened[a.id] { return x }
            let x = AVURLAsset(url: a.url(relativeTo: folder))
            opened[a.id] = x
            return x
        }

        // 마이크 파일도 만드는 동안 붙잡아 둔다 (풀리면 트랙을 넣을 수 없다)
        var openedMics: [UUID: AVURLAsset] = [:]
        func micAsset(_ id: UUID, _ url: URL) -> AVURLAsset {
            if let x = openedMics[id] { return x }
            let x = AVURLAsset(url: url)
            openedMics[id] = x
            return x
        }

        let video = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!
        var clipAudio: [AVMutableCompositionTrack] = []
        var clipAudioRanges: [(track: Int, range: CMTimeRange, clip: Clip)] = []
        // 녹화와 따로 녹음한 마이크: 트랙 하나에 클립 순서대로 (영상 클립과 같이 잘리고 빨라진다)
        var micTrack: AVMutableCompositionTrack?
        var micRanges: [(range: CMTimeRange, clip: Clip)] = []

        // 트랙마다 지금까지 채운 끝 시간. 빈 구간만 있는 트랙은 timeRange가 유효하지 않을 수 있어서
        // (이미지 클립이 맨 앞일 때) AVFoundation에 묻지 않고 직접 기록한다
        var ends: [ObjectIdentifier: CMTime] = [:]
        func end(of track: AVMutableCompositionTrack) -> CMTime { ends[ObjectIdentifier(track)] ?? .zero }
        func setEnd(_ track: AVMutableCompositionTrack, _ t: CMTime) { ends[ObjectIdentifier(track)] = t }

        /// 트랙 끝을 t까지 빈 구간으로 채운다 (뒤에 넣을 조각이 제자리에 오게)
        func pad(_ track: AVMutableCompositionTrack, to t: CMTime) {
            let e = end(of: track)
            if t > e {
                track.insertEmptyTimeRange(CMTimeRange(start: e, end: t))
                setEnd(track, t)
            }
        }

        var cursor = CMTime.zero
        for clip in project.clips {
            guard let media = project.asset(clip.assetID) else { continue }
            let length = time(clip.sourceDuration)
            var output = length
            pad(video, to: cursor)
            if media.kind == .video {
                let source = avAsset(media)
                let range = CMTimeRange(start: time(clip.start), duration: length)
                if let track = try await source.loadTracks(withMediaType: .video).first {
                    try video.insertTimeRange(range, of: track, at: cursor)
                } else {
                    video.insertEmptyTimeRange(CMTimeRange(start: cursor, duration: length))
                }
                var filled = [video]
                for (k, track) in try await source.loadTracks(withMediaType: .audio).enumerated() {
                    while clipAudio.count <= k {
                        clipAudio.append(composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!)
                    }
                    pad(clipAudio[k], to: cursor)
                    if (try? clipAudio[k].insertTimeRange(range, of: track, at: cursor)) != nil { filled.append(clipAudio[k]) }
                }
                if let micURL = media.micURL(relativeTo: folder),
                   let micSource = try? await micAsset(media.id, micURL).loadTracks(withMediaType: .audio).first,
                   let micDuration = try? await micSource.load(.timeRange).end {
                    // 마이크 파일이 영상보다 조금 짧을 수 있어 있는 만큼만 넣는다
                    let micRange = CMTimeRange(start: range.start, end: min(range.end, micDuration))
                    if micRange.duration > .zero {
                        if micTrack == nil {
                            micTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
                        }
                        if let micTrack {
                            pad(micTrack, to: cursor)
                            if (try? micTrack.insertTimeRange(micRange, of: micSource, at: cursor)) != nil {
                                filled.append(micTrack)
                                micRanges.append((CMTimeRange(start: cursor, duration: length), clip))
                            }
                        }
                    }
                }
                if abs(clip.speed - 1) > 0.001 {
                    output = CMTimeMultiplyByFloat64(length, multiplier: 1 / clip.speed)
                    composition.scaleTimeRange(CMTimeRange(start: cursor, duration: length), toDuration: output)
                }
                for t in filled { setEnd(t, cursor + output) }
            } else {
                // 이미지는 빈 구간으로 두고 합성기가 그린다
                video.insertEmptyTimeRange(CMTimeRange(start: cursor, duration: length))
                setEnd(video, cursor + length)
            }
            for k in clipAudio.indices { clipAudioRanges.append((k, CMTimeRange(start: cursor, duration: output), clip)) }
            // 속도를 바꾸면 반올림 때문에 계산한 길이와 실제 트랙 끝이 조금 다를 수 있어, 유효하면 실제 끝을 따른다
            cursor = cursor + output
            let real = video.timeRange.end
            if real.isValid, real.isNumeric, real > cursor { cursor = real }
            setEnd(video, cursor)
        }

        // 배경음악·효과음: 클립마다 트랙 하나 (겹쳐도 되게)
        var musicTracks: [(AVMutableCompositionTrack, AudioClip)] = []
        for clip in project.audioClips {
            guard let media = project.asset(clip.assetID),
                  let source = try await avAsset(media).loadTracks(withMediaType: .audio).first,
                  let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            else { continue }
            if clip.at > 0 { track.insertEmptyTimeRange(CMTimeRange(start: .zero, duration: time(clip.at))) }
            setEnd(track, time(clip.at + clip.duration))
            try? track.insertTimeRange(CMTimeRange(start: time(clip.start), duration: time(clip.duration)), of: source, at: time(clip.at))
            musicTracks.append((track, clip))
        }

        // 영상 트랙을 텍스트·오디오 끝까지 늘린다 (그 뒤에도 텍스트와 배경이 보이게)
        let compositionEnd = composition.duration.isNumeric ? composition.duration : .zero
        pad(video, to: max(time(max(project.outputDuration, 0.1)), compositionEnd))
        // 합성 지시는 컴포지션 전체를 빈틈없이 덮어야 한다 (모자라면 "could not be composed"로 전부 실패)
        let total = composition.duration

        // 캔버스
        var canvas = project.canvasSize
        if let shortSide {
            let s = shortSide / min(canvas.width, canvas.height)
            canvas = CGSize(width: CGFloat(Int(canvas.width * s) & ~1), height: CGFloat(Int(canvas.height * s) & ~1))
        }

        settings.update(project: project)
        let instruction = SnapInstruction(timeRange: CMTimeRange(start: .zero, duration: total),
                                          videoTrackID: video.trackID, settings: settings)
        let config = AVVideoComposition.Configuration(
            customVideoCompositorClass: SnapCompositor.self,
            frameDuration: CMTime(value: 1, timescale: 60),
            instructions: [instruction],
            renderSize: canvas
        )
        let videoComposition = AVVideoComposition(configuration: config)

        // 볼륨: 클립별 볼륨과 페이드 × 전체 볼륨
        let master = project.muted ? 0 : Float(project.volume)
        var params: [AVMutableAudioMixInputParameters] = []
        for (k, track) in clipAudio.enumerated() {
            let p = AVMutableAudioMixInputParameters(track: track)
            for item in clipAudioRanges where item.track == k {
                applyVolume(p, range: item.range, volume: Float(item.clip.volume) * master,
                            fadeIn: item.clip.fadeIn, fadeOut: item.clip.fadeOut)
            }
            params.append(p)
        }
        if let micTrack {
            let p = AVMutableAudioMixInputParameters(track: micTrack)
            for item in micRanges {
                // 배속이 걸린 클립은 출력 길이로 줄여서 볼륨 구간을 맞춘다
                let out = CMTimeRange(start: item.range.start, duration: time(item.clip.outputDuration))
                applyVolume(p, range: out, volume: Float(item.clip.micVolume) * master,
                            fadeIn: item.clip.fadeIn, fadeOut: item.clip.fadeOut)
            }
            params.append(p)
        }
        for (track, clip) in musicTracks {
            let p = AVMutableAudioMixInputParameters(track: track)
            applyVolume(p, range: CMTimeRange(start: time(clip.at), duration: time(clip.duration)),
                        volume: Float(clip.volume) * master, fadeIn: clip.fadeIn, fadeOut: clip.fadeOut)
            params.append(p)
        }
        let mix = AVMutableAudioMix()
        mix.inputParameters = params

        return BuiltComposition(composition: composition, videoComposition: videoComposition,
                                audioMix: params.isEmpty ? nil : mix, renderSize: canvas)
    }

    /// range 동안 volume으로, 앞뒤는 페이드
    private static func applyVolume(_ p: AVMutableAudioMixInputParameters, range: CMTimeRange, volume: Float, fadeIn: Double, fadeOut: Double) {
        let length = range.duration.seconds
        let inLen = min(fadeIn, length / 2), outLen = min(fadeOut, length / 2)
        let ts: CMTimeScale = 600
        if inLen > 0.01 {
            p.setVolumeRamp(fromStartVolume: 0, toEndVolume: volume,
                            timeRange: CMTimeRange(start: range.start, duration: CMTime(seconds: inLen, preferredTimescale: ts)))
        } else {
            p.setVolume(volume, at: range.start)
        }
        if outLen > 0.01 {
            let start = range.end - CMTime(seconds: outLen, preferredTimescale: ts)
            p.setVolume(volume, at: range.start + CMTime(seconds: inLen, preferredTimescale: ts))
            p.setVolumeRamp(fromStartVolume: volume, toEndVolume: 0,
                            timeRange: CMTimeRange(start: start, duration: CMTime(seconds: outLen, preferredTimescale: ts)))
        }
    }
}

/// 이미지 미디어를 Core Image로 읽고, 녹화 커서 기록을 모은다 (합성기 재료)
enum MediaLoader {
    /// 미디어의 길이·크기·소리 정보가 비어 있으면 파일을 읽어 채운다 (손으로 쓴 project.json, 예전 형식)
    @available(macOS 26.0, *)
    @MainActor
    static func fillMissingInfo(_ project: VideoProject, folder: URL) async -> VideoProject {
        var p = project
        for i in p.assets.indices {
            let url = p.assets[i].url(relativeTo: folder)
            switch p.assets[i].kind {
            case .video, .audio:
                guard p.assets[i].duration == 0 || (p.assets[i].kind == .video && p.assets[i].width == 0),
                      let info = try? await EditorModel.inspect(url) else { continue }
                p.assets[i].duration = info.duration
                p.assets[i].width = info.size.width
                p.assets[i].height = info.size.height
                p.assets[i].hasAudio = info.hasAudio
            case .image:
                guard p.assets[i].width == 0, let image = NSImage(contentsOf: url), let rep = image.representations.first else { continue }
                p.assets[i].width = Double(rep.pixelsWide > 0 ? rep.pixelsWide : Int(image.size.width))
                p.assets[i].height = Double(rep.pixelsHigh > 0 ? rep.pixelsHigh : Int(image.size.height))
            }
        }
        return p
    }

    static func images(for project: VideoProject, folder: URL) -> [UUID: CIImage] {
        var out: [UUID: CIImage] = [:]
        for a in project.assets where a.kind == .image {
            if let img = CIImage(contentsOf: a.url(relativeTo: folder), options: [.applyOrientationProperty: true]) { out[a.id] = img }
        }
        return out
    }

    /// 녹화 미디어마다 커서·클릭 기록. 이 폴더의 녹화는 이 폴더의 cursor.json, 다른 녹화 폴더에서 가져온 녹화는 그 파일 옆의 cursor.json
    static func cursors(for project: VideoProject, folder: URL) -> [UUID: CursorTrack] {
        var out: [UUID: CursorTrack] = [:]
        for asset in project.assets where asset.isRecording || asset.id == VideoProject.recordingAssetID {
            let recordingFolder = asset.id == VideoProject.recordingAssetID
                ? folder : asset.url(relativeTo: folder).deletingLastPathComponent()
            if let track = RecordingStore.load(CursorTrack.self, from: RecordingStore.cursorURL(in: recordingFolder)) {
                out[asset.id] = track
            }
        }
        return out
    }
}
