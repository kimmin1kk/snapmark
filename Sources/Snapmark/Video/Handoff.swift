import AVFoundation
import AppKit
import SnapmarkCore

/// 다른 편집 툴로 넘기기: 클립마다 이미 자르고 배속·확대·커서·클릭 표시·모자이크까지 입힌 파일을 만들고,
/// 그 파일들을 차례대로 놓은 타임라인(FCPXML, Final Cut Pro 7 XML)과 텍스트 자막(SRT)을 함께 쓴다.
/// 모자이크를 구워 넣으므로 넘긴 파일에 가린 내용이 남지 않는다. 크로스페이드는 컷으로 바뀐다.
///   Snapmark --handoff <편집 폴더> [--out <폴더>]
@available(macOS 26.0, *)
@MainActor
enum Handoff {
    struct Result {
        let folder: URL
        let clips: Int
        let audio: Int
    }

    static func export(project: VideoProject, folder: URL, to out: URL, status: (String) -> Void = { _ in }) async throws -> Result {
        let fm = FileManager.default
        try? fm.removeItem(at: out)
        try fm.createDirectory(at: out.appendingPathComponent("media"), withIntermediateDirectories: true)
        try fm.createDirectory(at: out.appendingPathComponent("audio"), withIntermediateDirectories: true)

        let images = MediaLoader.images(for: project, folder: folder)
        let cursors = MediaLoader.cursors(for: project, folder: folder)
        let starts = project.outputStarts
        var video: [Interchange.Item] = []
        var offset = 0.0
        for (i, clip) in project.clips.enumerated() {
            status(L("클립 \(i + 1)/\(project.clips.count) 만드는 중…", "Rendering clip \(i + 1) of \(project.clips.count)…"))
            // 이미지는 파일을 그대로 넘기고 클립 길이만 정한다 (편집 툴이 정지 화면으로 쓴다)
            if let asset = project.asset(clip.assetID), asset.kind == .image {
                let src = asset.url(relativeTo: folder)
                let name = String(format: "%03d %@", i + 1, safe(asset.name))
                let url = out.appendingPathComponent("media/\(name).\(src.pathExtension.isEmpty ? "png" : src.pathExtension)")
                try? fm.removeItem(at: url)
                try fm.copyItem(at: src, to: url)
                let d = frameExact(clip.outputDuration)
                video.append(.init(name: name, url: url, offset: offset, duration: d, hasVideo: true, hasAudio: false))
                offset += d
                continue
            }
            // 이 클립만 남긴 프로젝트: 텍스트와 따로 넣은 오디오는 빼고, 모자이크는 이 클립 구간만 클립 시작 기준으로 옮긴다
            var one = project
            var c = clip
            c.transition = 0
            one.clips = [c]
            one.texts = []
            one.audioClips = []
            let begin = starts[i], end = begin + clip.outputDuration
            one.blurs = project.blurs.compactMap { b in
                let lo = max(b.at, begin), hi = min(b.at + b.duration, end)
                guard hi - lo > 0.01 else { return nil }
                var moved = b
                moved.at = lo - begin
                moved.duration = hi - lo
                return moved
            }
            let settings = RenderSettings(project: one, images: images, cursors: cursors)
            let built = try await CompositionBuilder.build(project: one, folder: folder, settings: settings)
            let name = String(format: "%03d %@", i + 1, safe(project.asset(clip.assetID)?.name ?? "clip"))
            let url = out.appendingPathComponent("media/\(name).mov")
            try await Exporter.export(built, format: .h264, resolution: .original, to: url) { _ in }
            // 파일은 오디오 꼬리 때문에 조금 길 수 있어서, 타임라인에는 클립의 원래 길이(프레임 단위)를 쓴다
            let d = frameExact(clip.outputDuration)
            let hasAudio = !(try await AVURLAsset(url: url).loadTracks(withMediaType: .audio)).isEmpty
            video.append(.init(name: name, url: url, offset: offset, duration: d, hasVideo: true, hasAudio: hasAudio))
            offset += d
        }

        var audio: [Interchange.Item] = []
        for (i, a) in project.audioClips.enumerated() {
            guard let asset = project.asset(a.assetID) else { continue }
            status(L("오디오 \(i + 1)/\(project.audioClips.count) 만드는 중…", "Rendering audio \(i + 1) of \(project.audioClips.count)…"))
            let name = String(format: "%02d %@", i + 1, safe(asset.name))
            let url = out.appendingPathComponent("audio/\(name).m4a")
            try await exportAudio(asset.url(relativeTo: folder), clip: a, masterVolume: project.muted ? 0 : project.volume, to: url)
            audio.append(.init(name: name, url: url, offset: a.at, duration: a.end - a.start, hasVideo: false, hasAudio: true))
        }

        let size = project.canvasSize
        let title = folder.lastPathComponent
        try Interchange.fcpxml(title: title, width: Int(size.width), height: Int(size.height), video: video, audio: audio)
            .write(to: out.appendingPathComponent("\(title).fcpxml"), atomically: true, encoding: .utf8)
        try Interchange.xmeml(title: title, width: Int(size.width), height: Int(size.height), video: video, audio: audio)
            .write(to: out.appendingPathComponent("\(title) (Premiere).xml"), atomically: true, encoding: .utf8)
        // 텍스트는 크로스페이드가 컷으로 바뀐 만큼 밀린 새 타임라인 시각에 맞춘다
        let captions = project.texts.map { t -> Interchange.Caption in
            .init(text: t.text, at: shifted(t.at, project: project, video: video), duration: t.duration)
        }
        try Interchange.srt(captions).write(to: out.appendingPathComponent("\(title) texts.srt"), atomically: true, encoding: .utf8)
        try readme(title: title).write(to: out.appendingPathComponent("README.txt"), atomically: true, encoding: .utf8)
        return Result(folder: out, clips: video.count, audio: audio.count)
    }

    /// 프레임 경계에 맞춘 길이 (이어 붙여도 프레임이 어긋나지 않게)
    private static func frameExact(_ seconds: Double) -> Double {
        Double(max(1, Interchange.frames(seconds))) / Double(Interchange.fps)
    }

    /// 원래 출력 시각 → 넘긴 타임라인 시각 (그 시각이 든 클립의 새 시작 + 클립 안 시각)
    private static func shifted(_ t: Double, project: VideoProject, video: [Interchange.Item]) -> Double {
        let starts = project.outputStarts
        guard let i = starts.lastIndex(where: { $0 <= t + 0.0001 }), i < video.count else { return t }
        return video[i].offset + (t - starts[i])
    }

    private static func exportAudio(_ src: URL, clip: AudioClip, masterVolume: Double, to url: URL) async throws {
        let asset = AVURLAsset(url: src)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first,
              let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let start = CMTime(seconds: clip.start, preferredTimescale: 600), end = CMTime(seconds: clip.end, preferredTimescale: 600)
        session.timeRange = CMTimeRange(start: start, end: end)
        let v = Float(clip.volume * masterVolume)
        let params = AVMutableAudioMixInputParameters(track: track)
        params.setVolume(v, at: start)
        if clip.fadeIn > 0 {
            params.setVolumeRamp(fromStartVolume: 0, toEndVolume: v, timeRange: CMTimeRange(start: start, duration: CMTime(seconds: clip.fadeIn, preferredTimescale: 600)))
        }
        if clip.fadeOut > 0 {
            params.setVolumeRamp(fromStartVolume: v, toEndVolume: 0, timeRange: CMTimeRange(start: end - CMTime(seconds: clip.fadeOut, preferredTimescale: 600), end: end))
        }
        let mix = AVMutableAudioMix()
        mix.inputParameters = [params]
        session.audioMix = mix
        try? FileManager.default.removeItem(at: url)
        try await session.export(to: url, as: .m4a)
    }

    private static func safe(_ s: String) -> String {
        String(s.map { "/:\\".contains($0) ? "-" : $0 }).trimmingCharacters(in: .whitespaces)
    }

    private static func readme(title: String) -> String {
        """
        \(title): exported from Snapmark for another video editor

        Final Cut Pro or DaVinci Resolve: import "\(title).fcpxml".
        Premiere Pro or DaVinci Resolve: import "\(title) (Premiere).xml".
        Texts and captions: import "\(title) texts.srt" as captions, or use it as a list.

        media/  one file per clip, already trimmed and at its speed, with zoom, cursor, click highlight
                and mosaic burned in. Texts are not burned in. Still images are the original image files
                (a slow zoom on a still is not included).
        audio/  each music or sound clip, trimmed, with its volume and fades.

        Keep this folder together. If you move it, relink the media in your editor.
        Crossfades between clips are cuts here.
        """
    }

    /// 명령줄: Snapmark --handoff <편집 폴더> [--out <폴더>]
    static func run(args: [String]) async -> Int32 {
        guard let i = args.firstIndex(of: "--handoff"), i + 1 < args.count else { return 1 }
        let folder = URL(fileURLWithPath: (args[i + 1] as NSString).expandingTildeInPath, isDirectory: true)
        guard let loaded = RecordingStore.load(VideoProject.self, from: RecordingStore.projectURL(in: folder)) else {
            print("could not read \(RecordingStore.projectURL(in: folder).path)")
            return 1
        }
        let project = await MediaLoader.fillMissingInfo(loaded, folder: folder)
        let out = args.firstIndex(of: "--out").flatMap { $0 + 1 < args.count ? URL(fileURLWithPath: (args[$0 + 1] as NSString).expandingTildeInPath, isDirectory: true) : nil }
            ?? folder.deletingLastPathComponent().appendingPathComponent("\(folder.lastPathComponent) for editors", isDirectory: true)
        do {
            let r = try await export(project: project, folder: folder, to: out) { print($0) }
            print("handoff \(r.folder.path) (\(r.clips) clips, \(r.audio) audio)")
            return 0
        } catch {
            print("handoff failed: \(error)")
            return 1
        }
    }
}
