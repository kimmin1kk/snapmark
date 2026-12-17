import AVFoundation
import AppKit
import Observation
import SnapmarkCore
import UniformTypeIdentifiers

/// 타임라인에서 고른 것
enum EditorSelection: Equatable {
    case clip(UUID), audio(UUID), text(UUID), zoom(UUID), blur(UUID)
    /// 라이브러리의 미디어
    case asset(UUID)
}

/// 편집기 상태: 미디어 라이브러리, 편집 내용, 재생, 선택, 실행 취소, 저장, 내보내기
@available(macOS 26.0, *)
@MainActor
@Observable
final class EditorModel {
    let folder: URL
    let player = AVPlayer()

    var project: VideoProject {
        didSet {
            guard project != oldValue else { return }
            if project.assets != oldValue.assets { reloadMedia() }
            settings.update(project: project)
            scheduleRebuild()
            scheduleSave()
        }
    }

    /// 출력 시간 기준 재생 위치 (초)
    var playhead: Double = 0
    /// 재생하려는 상태 (미리보기를 다시 만들거나 버퍼링할 때 실제 재생 속도와 잠깐 다를 수 있어 따로 둔다)
    var isPlaying = false
    /// 미리보기를 다시 만드는 중이면 true (그동안 재생 위치가 0으로 튀어 보이지 않게)
    @ObservationIgnored private var isRebuilding = false
    /// 편집기 창들이 함께 쓰는 복사한 항목
    @ObservationIgnored static var clipboard: TimelineItem?
    var selection: EditorSelection?
    /// 타임라인 확대 정도: 1초당 픽셀
    var pixelsPerSecond: Double = 60

    /// 미디어 썸네일: 라이브러리용 한 장, 타임라인용 여러 장
    var posters: [UUID: CGImage] = [:]
    var filmstrips: [UUID: [CGImage]] = [:]
    var cursors: [UUID: CursorTrack] = [:]

    /// 타임라인에서 쓰는 미디어를 지우려 할 때 확인받을 미디어
    var pendingAssetRemoval: UUID?

    var exportFormat: ExportFormat = .h264
    var exportResolution: ExportResolution = .original
    var exportProgress: Double?
    var exportedURL: URL?
    /// 다른 편집 툴로 넘기는 중이면 지금 하는 일
    var handoffStatus: String?
    var errorMessage: String?
    /// 자동 자막을 만드는 중이면 진행 문구
    var captionStatus: String?

    @ObservationIgnored private let settings: RenderSettings
    @ObservationIgnored private var rebuildTask: Task<Void, Never>?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var undoStack: [VideoProject] = []
    @ObservationIgnored private var redoStack: [VideoProject] = []

    var title: String { folder.lastPathComponent }
    var recordingCursor: CursorTrack? { cursors[VideoProject.recordingAssetID] }
    /// 프로젝트의 모든 녹화에서 기록된 클릭 수 (가져온 다른 녹화 포함)
    var recordedClickCount: Int {
        cursors.filter { id, _ in project.asset(id) != nil }.values.reduce(0) { $0 + $1.clicks.count }
    }

    init(folder: URL) {
        self.folder = folder
        let project = RecordingStore.load(VideoProject.self, from: RecordingStore.projectURL(in: folder)) ?? VideoProject()
        self.project = project
        self.settings = RenderSettings(project: project)

        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self, !self.isRebuilding else { return }
                self.playhead = time.seconds.isFinite ? time.seconds : 0
                // 끝까지 재생해서 멈췄으면 재생 상태도 내린다
                if self.isPlaying, self.player.rate == 0, self.playhead >= self.project.outputDuration - 0.05 {
                    self.isPlaying = false
                }
            }
        }
        Task { await self.prepare() }
    }

    /// 예전 형식이면 녹화 크기를 채우고, 미디어와 썸네일을 읽고, 첫 미리보기를 만든다
    private func prepare() async {
        let p = await MediaLoader.fillMissingInfo(project, folder: folder)
        if p != project { project = p }
        reloadMedia()
        // 미리보기를 먼저 만들고 썸네일은 그다음 (썸네일 만드는 동안 재생을 누르면 처음으로 튀던 문제)
        await rebuild()
        for a in project.assets { await makeThumbnails(for: a) }
    }

    func close() {
        player.pause()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
        saveNow()
    }

    private func reloadMedia() {
        cursors = MediaLoader.cursors(for: project, folder: folder)
        settings.update(images: MediaLoader.images(for: project, folder: folder), cursors: cursors)
    }

    // MARK: - 미디어 라이브러리

    struct MediaInfo { var duration: Double; var size: CGSize; var hasAudio: Bool; var hasVideo: Bool }

    static func inspect(_ url: URL) async throws -> MediaInfo {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        var size = CGSize.zero
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        if let track = videoTracks.first {
            let natural = try await track.load(.naturalSize)
            let transform = try await track.load(.preferredTransform)
            let r = CGRect(origin: .zero, size: natural).applying(transform)
            size = CGSize(width: abs(r.width), height: abs(r.height))
        }
        let audio = try await asset.loadTracks(withMediaType: .audio)
        return MediaInfo(duration: duration.isFinite ? duration : 0, size: size, hasAudio: !audio.isEmpty, hasVideo: !videoTracks.isEmpty)
    }

    /// 파일들을 라이브러리에 넣는다 (영상·이미지·오디오). 넣은 미디어 ID
    @discardableResult
    func importFiles(_ urls: [URL]) async -> [UUID] {
        var added: [MediaAsset] = []
        for var url in urls {
            // 다른 Snapmark 녹화 폴더: 그 안의 recording.mov를 커서·클릭 기록, 마이크와 함께 가져온다
            var recordingFolder: URL?
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                guard FileManager.default.fileExists(atPath: RecordingStore.recordingURL(in: url).path) else { continue }
                recordingFolder = url
                url = RecordingStore.recordingURL(in: url)
            } else if url.lastPathComponent == RecordingStore.recordingURL(in: URL(fileURLWithPath: "/")).lastPathComponent,
                      FileManager.default.fileExists(atPath: RecordingStore.cursorURL(in: url.deletingLastPathComponent()).path) {
                recordingFolder = url.deletingLastPathComponent()
            }
            if let recordingFolder, let info = try? await Self.inspect(url), info.duration > 0 {
                let mic = recordingFolder.appendingPathComponent(MicRecorder.fileName)
                var asset = MediaAsset(kind: .video, path: url.path, name: recordingFolder.lastPathComponent, duration: info.duration,
                                       width: info.size.width, height: info.size.height, hasAudio: info.hasAudio, isRecording: true,
                                       micPath: FileManager.default.fileExists(atPath: mic.path) ? mic.path : nil)
                // 그 녹화가 커서를 따로 기록했는지는 그 폴더의 project.json에 있다
                let theirs = RecordingStore.load(VideoProject.self, from: RecordingStore.projectURL(in: recordingFolder))
                asset.cursorOverlay = theirs?.asset(VideoProject.recordingAssetID)?.cursorOverlay
                // 카메라도 같이 찍었으면 이어 준다
                let camera = recordingFolder.appendingPathComponent(CameraRecorder.fileName)
                if FileManager.default.fileExists(atPath: camera.path) {
                    asset.cameraPath = camera.path
                    asset.cameraOffset = theirs?.asset(VideoProject.recordingAssetID)?.cameraOffset
                }
                added.append(asset)
                continue
            }
            let type = UTType(filenameExtension: url.pathExtension) ?? .data
            let name = url.deletingPathExtension().lastPathComponent
            if type.conforms(to: .image), let image = NSImage(contentsOf: url),
               let rep = image.representations.first {
                let w = rep.pixelsWide > 0 ? Double(rep.pixelsWide) : image.size.width
                let h = rep.pixelsHigh > 0 ? Double(rep.pixelsHigh) : image.size.height
                added.append(MediaAsset(kind: .image, path: url.path, name: name, width: w, height: h))
            } else if type.conforms(to: .audiovisualContent), let info = try? await Self.inspect(url), info.duration > 0 {
                let kind: MediaAsset.Kind = info.hasVideo ? .video : .audio
                added.append(MediaAsset(kind: kind, path: url.path, name: name, duration: info.duration,
                                        width: info.size.width, height: info.size.height, hasAudio: info.hasAudio))
            }
        }
        if added.count < urls.count {
            errorMessage = L("넣지 못한 파일이 있습니다. 영상, 이미지, 오디오 파일만 넣을 수 있어요.", "Some files were skipped. Only video, image and audio files can be added.")
        }
        guard !added.isEmpty else { return [] }
        edit { $0.assets.append(contentsOf: added) }
        // 가져온 녹화의 클릭 기록을 읽고, 그 녹화의 자동 확대를 만든다
        if added.contains(where: \.isRecording) {
            cursors = MediaLoader.cursors(for: project, folder: folder)
            let autos = added.filter(\.isRecording).flatMap { a in
                Zoom.autoSegments(from: cursors[a.id]?.clicks ?? [], duration: a.duration, asset: a.id)
            }
            if !autos.isEmpty { edit { $0.zooms = ($0.zooms + autos).sorted { $0.start < $1.start } } }
            reloadMedia()
        }
        for a in added { await makeThumbnails(for: a) }
        return added.map(\.id)
    }

    func chooseFilesToImport() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.allowedContentTypes = [.audiovisualContent, .image]
        panel.message = L("넣을 영상, 이미지, 오디오나 Snapmark 녹화 폴더를 고르세요", "Choose videos, images, audio or a Snapmark recording folder")
        guard panel.runModal() == .OK else { return }
        let urls = panel.urls
        Task { await importFiles(urls) }
    }

    /// 미디어를 타임라인에 넣는다. 영상·이미지는 영상 트랙(t 근처 경계, 없으면 끝), 오디오는 오디오 트랙(t, 없으면 재생 위치)
    func addToTimeline(_ id: UUID, atOutput t: Double? = nil) {
        guard let a = project.asset(id) else { return }
        if a.kind == .audio {
            var newID: UUID?
            edit { newID = $0.insertAudio(asset: id, at: t ?? playhead) }
            if let newID { selection = .audio(newID) }
        } else {
            var newID: UUID?
            edit { p in newID = p.insertClip(asset: id, at: t.map { p.insertionIndex(atOutput: $0) }) }
            if let newID { selection = .clip(newID) }
        }
    }

    /// 영상의 소리만 오디오 트랙에 넣는다
    func addSoundToTimeline(_ id: UUID, atOutput t: Double? = nil) {
        var newID: UUID?
        edit { newID = $0.insertAudio(asset: id, at: t ?? playhead) }
        if let newID { selection = .audio(newID) }
    }

    func removeAsset(_ id: UUID) {
        selection = nil
        pendingAssetRemoval = nil
        edit { $0.removeAsset(id) }
    }

    func revealAsset(_ id: UUID) {
        guard let a = project.asset(id) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([a.url(relativeTo: folder)])
    }

    private func makeThumbnails(for a: MediaAsset) async {
        let url = a.url(relativeTo: folder)
        switch a.kind {
        case .image:
            if let src = CGImageSourceCreateWithURL(url as CFURL, nil),
               let img = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                   kCGImageSourceCreateThumbnailFromImageAlways: true,
                   kCGImageSourceThumbnailMaxPixelSize: 240,
                   kCGImageSourceCreateThumbnailWithTransform: true,
               ] as CFDictionary) {
                posters[a.id] = img
                filmstrips[a.id] = [img]
            }
        case .video:
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.maximumSize = CGSize(width: 240, height: 240)
            generator.appliesPreferredTrackTransform = true
            let tolerance = CMTime(seconds: 0.5, preferredTimescale: 600)
            generator.requestedTimeToleranceBefore = tolerance
            generator.requestedTimeToleranceAfter = tolerance
            let count = max(1, min(40, Int(a.duration / 1.5)))
            let times = (0..<count).map { CMTime(seconds: a.duration * (Double($0) + 0.5) / Double(count), preferredTimescale: 600) }
            var frames: [CGImage] = []
            for await result in generator.images(for: times) {
                if let img = try? result.image { frames.append(img) }
            }
            if let first = frames.first { posters[a.id] = first }
            filmstrips[a.id] = frames
        case .audio:
            break
        }
    }

    // MARK: - 편집 (실행 취소 가능)

    /// 바꾸기 전 상태를 실행 취소 목록에 넣고 바꾼다
    func edit(_ change: (inout VideoProject) -> Void) {
        var p = project
        change(&p)
        guard p != project else { return }
        undoStack.append(project)
        if undoStack.count > 200 { undoStack.removeFirst() }
        redoStack.removeAll()
        project = p
        // 한 번에 끝나는 편집은 바로 저장한다 (혹시 꺼져도 직전 편집까지 남게)
        saveNow()
    }

    /// 드래그처럼 이어지는 편집: 시작할 때 한 번만 실행 취소 지점을 남기고, 그 뒤에는 바로 바꾼다
    func beginContinuousEdit() {
        undoStack.append(project)
        redoStack.removeAll()
    }

    func editContinuously(_ change: (inout VideoProject) -> Void) {
        var p = project
        change(&p)
        project = p
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(project)
        project = prev
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(project)
        project = next
    }

    func splitAtPlayhead() {
        edit { $0.split(atOutput: playhead) }
    }

    func deleteSelection() {
        guard let current = selection else { return }
        // 선택을 먼저 풀어야 설정 패널이 지워진 것을 읽으려 하지 않는다
        selection = nil
        switch current {
        case .clip(let id): edit { $0.deleteClip(id) }
        case .audio(let id): edit { $0.audioClips.removeAll { $0.id == id } }
        case .text(let id): edit { $0.texts.removeAll { $0.id == id } }
        case .zoom(let id): edit { $0.zooms.removeAll { $0.id == id } }
        case .blur(let id): edit { $0.blurs.removeAll { $0.id == id } }
        case .asset(let id):
            if project.usageCount(of: id) > 0 {
                selection = current
                pendingAssetRemoval = id // 라이브러리가 확인 창을 띄운다
            } else {
                removeAsset(id)
            }
        }
    }

    /// 재생 위치에 텍스트를 넣고 고른다
    func addTextAtPlayhead() {
        let text = TextOverlay(text: L("텍스트", "Text"), at: min(playhead, max(project.outputDuration - 0.5, 0)), fontName: FontMemory.last)
        edit { $0.texts.append(text) }
        selection = .text(text.id)
    }

    /// 재생 위치에 모자이크 영역을 넣고 고른다 (미리보기에서 끌어 옮기고 크기를 바꾼다)
    func addBlurAtPlayhead() {
        let blur = BlurRegion(at: min(playhead, max(project.outputDuration - 0.5, 0)))
        edit { $0.blurs.append(blur) }
        selection = .blur(blur.id)
    }

    // MARK: - 복사·붙여넣기

    /// 고른 항목 (타임라인 항목만, 라이브러리 미디어는 아님)
    var selectedItem: TimelineItem? {
        switch selection {
        case .clip(let id): return project.clips.first { $0.id == id }.map { .clip($0) }
        case .audio(let id): return project.audioClips.first { $0.id == id }.map { .audio($0) }
        case .text(let id): return project.texts.first { $0.id == id }.map { .text($0) }
        case .blur(let id): return project.blurs.first { $0.id == id }.map { .blur($0) }
        case .zoom(let id): return project.zooms.first { $0.id == id }.map { .zoom($0) }
        case .asset, nil: return nil
        }
    }

    func copySelection() {
        guard let item = selectedItem else { return }
        Self.clipboard = item
    }

    func cutSelection() {
        guard let item = selectedItem else { return }
        Self.clipboard = item
        selection = nil
        edit { $0.remove(item) }
    }

    /// 복사한 항목을 재생 위치에 붙여 넣고 고른다
    func paste() {
        guard let item = Self.clipboard else { return }
        place(item, at: playhead)
    }

    /// 고른 항목을 바로 뒤에 하나 더 만든다
    func duplicateSelection() {
        guard let item = selectedItem else { return }
        place(item, at: project.outputEnd(of: item))
    }

    private func place(_ item: TimelineItem, at t: Double) {
        var pasted: TimelineItem?
        edit { pasted = $0.paste(item, atOutput: t) }
        switch pasted {
        case .clip(let c): selection = .clip(c.id)
        case .audio(let a): selection = .audio(a.id)
        case .text(let x): selection = .text(x.id)
        case .blur(let b): selection = .blur(b.id)
        case .zoom(let z): selection = .zoom(z.id)
        case nil: errorMessage = L("여기에는 붙여 넣을 수 없습니다. 원본 미디어가 라이브러리에 없거나, 확대를 놓을 영상이 없는 자리예요.", "Can't paste here: the source media is no longer in the library, or there is no video here for a zoom.")
        }
    }

    /// 재생 위치의 영상 클립에 2초짜리 확대를 넣는다 (녹화면 커서 따라가기)
    func addZoomAtPlayhead() {
        guard let loc = project.locate(atOutput: playhead), let a = project.asset(loc.clip.assetID), a.kind != .audio else { return }
        let limit = a.kind == .image ? loc.clip.end : a.duration
        let s = loc.sourceTime
        let zoom = ZoomSegment(assetID: a.id, start: s, end: min(s + 2, limit), scale: 2,
                               followsCursor: cursors[a.id]?.samples.isEmpty == false)
        edit { p in
            p.zooms.removeAll { $0.assetID == a.id && $0.start < zoom.end && $0.end > zoom.start }
            p.zooms.append(zoom)
            p.zooms.sort { $0.start < $1.start }
        }
        selection = .zoom(zoom.id)
    }

    /// 녹화 클릭 기록으로 자동 확대를 다시 만든다 (직접 넣은 확대는 그대로)
    /// 말을 받아써 자동 자막을 넣는다. 받아쓰는 동안 편집해도 되고, 끝나면 그때 타임라인에 맞춰 넣는다
    func generateCaptions() {
        guard captionStatus == nil else { return }
        captionStatus = L("준비 중…", "Preparing…")
        let snapshot = project, folder = folder, locale = Locale(identifier: SpeechCaptioner.language)
        Task { @MainActor in
            defer { captionStatus = nil }
            do {
                let lines = try await SpeechCaptioner.lines(for: snapshot, folder: folder, locale: locale) { self.captionStatus = $0 }
                edit { SpeechCaptioner.apply(lines, to: &$0) }
                if !project.texts.contains(where: \.isAutoCaption) {
                    errorMessage = L("알아들은 말이 없습니다. 자막 언어가 맞는지 확인해 주세요.", "No speech was recognized. Check the caption language.")
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func removeAutoCaptions() {
        edit { $0.texts.removeAll(where: \.isAutoCaption) }
    }

    func regenerateAutoZooms() {
        let autos = project.assets.flatMap { a in
            cursors[a.id].map { Zoom.autoSegments(from: $0.clicks, duration: a.duration, asset: a.id) } ?? []
        }
        guard !autos.isEmpty else { return }
        edit { p in
            let manual = p.zooms.filter { !$0.isAuto }
            let kept = autos.filter { a in !manual.contains { $0.assetID == a.assetID && $0.start < a.end && $0.end > a.start } }
            p.zooms = (manual + kept).sorted { $0.start < $1.start }
        }
    }

    func removeAutoZooms() {
        edit { $0.zooms.removeAll { $0.isAuto } }
    }

    // MARK: - 재생

    /// 재생·일시 정지. 실제 재생 속도 대신 "재생하려는 상태"를 기준으로 바꿔서, 미리보기를 다시 만드는 중에도 어긋나지 않는다
    func togglePlay() {
        if isPlaying {
            isPlaying = false
            player.pause()
        } else {
            if playhead >= project.outputDuration - 0.05 { seek(to: 0) }
            isPlaying = true
            player.play()
        }
    }

    func seek(to t: Double) {
        let clamped = min(max(t, 0), project.outputDuration)
        playhead = clamped
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func step(_ seconds: Double) { seek(to: playhead + seconds) }

    /// 타임라인 확대 범위 (1초당 픽셀). 가장 크게 하면 60fps 한 프레임이 40px쯤
    static let minPPS = 4.0
    static let maxPPS = 2400.0

    func zoomTimeline(by factor: Double) {
        pixelsPerSecond = min(max(pixelsPerSecond * factor, Self.minPPS), Self.maxPPS)
    }

    // MARK: - 미리보기 다시 만들기

    private func scheduleRebuild() {
        rebuildTask?.cancel()
        rebuildTask = Task {
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            await rebuild()
        }
    }

    private func rebuild() async {
        do {
            let b = try await CompositionBuilder.build(project: project, folder: folder, settings: settings)
            guard !Task.isCancelled else { return }
            let t = min(playhead, project.outputDuration)
            let item = AVPlayerItem(asset: b.composition)
            item.videoComposition = b.videoComposition
            item.audioMix = b.audioMix
            item.audioTimePitchAlgorithm = .spectral
            isRebuilding = true
            player.replaceCurrentItem(with: item)
            await player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            isRebuilding = false
            // 다시 만드는 동안 사용자가 누른 재생·정지를 따른다
            if isPlaying { player.play() } else { player.pause() }
        } catch {
            errorMessage = L("미리보기를 만들지 못했습니다: \(error.localizedDescription)", "Couldn't build the preview: \(error.localizedDescription)")
        }
    }

    // MARK: - 저장

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            saveNow()
        }
    }

    func saveNow() {
        RecordingStore.save(project, to: RecordingStore.projectURL(in: folder))
    }

    // MARK: - 내보내기

    var exportURL: URL {
        RecordingStore.root.appendingPathComponent("\(title).\(exportFormat.fileExtension)")
    }

    func export() {
        guard exportProgress == nil, !project.clips.isEmpty || !project.texts.isEmpty else { return }
        exportProgress = 0
        exportedURL = nil
        errorMessage = nil
        player.pause()
        let url = exportURL
        let format = exportFormat, resolution = exportResolution
        let light = ExportPreset.matching(format: format, resolution: resolution, aspect: project.aspect)?.light ?? false
        Task {
            do {
                // 내보내기는 지금 편집 상태와 고른 해상도로 새로 합성한다 (미리보기와 같은 합성기)
                let b = try await CompositionBuilder.build(project: project, folder: folder, settings: settings,
                                                           shortSide: resolution.shortSide)
                try await Exporter.export(b, format: format, resolution: resolution, light: light, to: url) { p in
                    Task { @MainActor in self.exportProgress = p }
                }
                exportedURL = url
            } catch {
                errorMessage = L("내보내지 못했습니다: \(error.localizedDescription)", "Export failed: \(error.localizedDescription)")
            }
            exportProgress = nil
        }
    }

    /// 다른 편집 툴로 넘길 폴더를 만든다: 클립별 파일, 오디오, FCPXML, Premiere XML, 텍스트 SRT
    func exportHandoff() {
        guard handoffStatus == nil, exportProgress == nil, !project.clips.isEmpty else { return }
        saveNow()
        player.pause()
        errorMessage = nil
        handoffStatus = L("준비 중…", "Preparing…")
        let out = RecordingStore.root.appendingPathComponent(L("\(title) 편집 툴용", "\(title) for editors"), isDirectory: true)
        let snapshot = project, folder = folder
        Task {
            do {
                let r = try await Handoff.export(project: snapshot, folder: folder, to: out) { s in self.handoffStatus = s }
                NSWorkspace.shared.activateFileViewerSelecting([r.folder])
            } catch {
                errorMessage = L("넘길 파일을 만들지 못했습니다: \(error.localizedDescription)", "Couldn't export for other editors: \(error.localizedDescription)")
            }
            handoffStatus = nil
        }
    }

    /// 단계 가이드 폴더를 만든다: 클릭마다 표시한 화면, guide.md, guide.pdf
    func exportStepGuide() {
        guard handoffStatus == nil, exportProgress == nil, !project.clips.isEmpty else { return }
        saveNow()
        player.pause()
        errorMessage = nil
        handoffStatus = L("준비 중…", "Preparing…")
        let out = RecordingStore.root.appendingPathComponent(L("\(title) 단계 가이드", "\(title) step guide"), isDirectory: true)
        let snapshot = project, folder = folder, title = title
        Task {
            do {
                let r = try await StepGuideExport.export(project: snapshot, folder: folder, title: title, to: out) { s in self.handoffStatus = s }
                NSWorkspace.shared.activateFileViewerSelecting([r.pdf])
            } catch {
                errorMessage = L("단계 가이드를 만들지 못했습니다: \(error.localizedDescription)", "Couldn't make the step guide: \(error.localizedDescription)")
            }
            handoffStatus = nil
        }
    }

    /// 내보낸 파일을 클립보드에 넣는다. 카카오톡이나 슬랙 채팅 창에 붙여 넣으면 파일로 보내진다
    func copyExport() {
        guard let exportedURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([exportedURL as NSURL])
    }

    func revealExport() {
        if let exportedURL { NSWorkspace.shared.activateFileViewerSelecting([exportedURL]) }
    }
}
