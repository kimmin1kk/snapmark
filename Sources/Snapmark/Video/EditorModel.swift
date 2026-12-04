import AVFoundation
import AppKit
import Observation
import SnapmarkCore

/// 편집기 상태: 편집 내용, 재생, 선택, 실행 취소, 저장, 내보내기
@available(macOS 26.0, *)
@MainActor
@Observable
final class EditorModel {
    let folder: URL
    let player = AVPlayer()
    let cursor: CursorTrack

    var project: VideoProject {
        didSet {
            guard project != oldValue else { return }
            settings.update(project: project)
            scheduleRebuild()
            scheduleSave()
        }
    }

    /// 출력 시간 기준 재생 위치 (초)
    var playhead: Double = 0
    var isPlaying = false
    var selectedClip: UUID?
    var selectedZoom: UUID?

    var exportFormat: ExportFormat = .h264
    var exportResolution: ExportResolution = .original
    var exportProgress: Double?
    var exportedURL: URL?
    var errorMessage: String?

    @ObservationIgnored private let asset: AVURLAsset
    @ObservationIgnored private let settings: RenderSettings
    @ObservationIgnored private var built: BuiltComposition?
    @ObservationIgnored private var rebuildTask: Task<Void, Never>?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var undoStack: [VideoProject] = []
    @ObservationIgnored private var redoStack: [VideoProject] = []

    var title: String { folder.lastPathComponent }

    init(folder: URL) {
        self.folder = folder
        self.asset = AVURLAsset(url: RecordingStore.recordingURL(in: folder))
        let cursor = RecordingStore.load(CursorTrack.self, from: RecordingStore.cursorURL(in: folder)) ?? CursorTrack()
        let project = RecordingStore.load(VideoProject.self, from: RecordingStore.projectURL(in: folder)) ?? VideoProject(sourceDuration: 0.1)
        self.cursor = cursor
        self.project = project
        self.settings = RenderSettings(project: project, cursor: cursor)

        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.playhead = time.seconds.isFinite ? time.seconds : 0
                self.isPlaying = self.player.rate != 0
            }
        }
        Task { await self.prepare() }
    }

    /// 녹화 길이를 확인하고 첫 미리보기를 만든다
    private func prepare() async {
        if let duration = try? await asset.load(.duration).seconds, duration > 0,
           abs(duration - project.sourceDuration) > 0.05 {
            // 저장된 길이가 실제 파일과 다르면 (녹화 직후 등) 맞춘다
            var p = project
            p.sourceDuration = duration
            if p.clips.count == 1 { p.clips[0].end = duration }
            project = p
        }
        await rebuild()
    }

    func close() {
        player.pause()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
        saveNow()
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
        if let id = selectedZoom {
            edit { $0.zooms.removeAll { $0.id == id } }
            selectedZoom = nil
        } else if let id = selectedClip {
            edit { $0.deleteClip(id) }
            selectedClip = nil
        }
    }

    /// 재생 위치에 2초짜리 확대를 넣는다 (커서 따라가기)
    func addZoomAtPlayhead() {
        let s = project.sourceTime(atOutput: playhead)
        let zoom = ZoomSegment(start: s, end: min(s + 2, project.sourceDuration), scale: 2, followsCursor: !cursor.samples.isEmpty)
        edit { p in
            p.zooms.removeAll { $0.start < zoom.end && $0.end > zoom.start }
            p.zooms.append(zoom)
            p.zooms.sort { $0.start < $1.start }
        }
        selectedZoom = zoom.id
        selectedClip = nil
    }

    /// 클릭 기록으로 자동 확대를 다시 만든다 (직접 넣은 확대는 그대로)
    func regenerateAutoZooms() {
        let autos = Zoom.autoSegments(from: cursor.clicks, duration: project.sourceDuration)
        edit { p in
            let manual = p.zooms.filter { !$0.isAuto }
            let kept = autos.filter { a in !manual.contains { $0.start < a.end && $0.end > a.start } }
            p.zooms = (manual + kept).sorted { $0.start < $1.start }
        }
    }

    func removeAutoZooms() {
        edit { $0.zooms.removeAll { $0.isAuto } }
    }

    // MARK: - 재생

    func togglePlay() {
        if player.rate != 0 {
            player.pause()
        } else {
            if playhead >= project.outputDuration - 0.05 { seek(to: 0) }
            player.play()
        }
        isPlaying = player.rate != 0
    }

    func seek(to t: Double) {
        let clamped = min(max(t, 0), project.outputDuration)
        playhead = clamped
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func step(_ seconds: Double) { seek(to: playhead + seconds) }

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
            let b = try await CompositionBuilder.build(asset: asset, project: project, settings: settings)
            guard !Task.isCancelled else { return }
            built = b
            let wasPlaying = player.rate != 0
            let t = min(playhead, project.outputDuration)
            let item = AVPlayerItem(asset: b.composition)
            item.videoComposition = b.videoComposition
            item.audioMix = b.audioMix
            item.audioTimePitchAlgorithm = .spectral
            player.replaceCurrentItem(with: item)
            await player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            if wasPlaying { player.play() }
        } catch {
            errorMessage = "미리보기를 만들지 못했습니다: \(error.localizedDescription)"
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
        guard exportProgress == nil else { return }
        exportProgress = 0
        exportedURL = nil
        errorMessage = nil
        player.pause()
        let url = exportURL
        let format = exportFormat, resolution = exportResolution
        Task {
            do {
                // 내보내기는 지금 편집 상태로 새로 만든다 (미리보기와 같은 합성 함수)
                let b = try await CompositionBuilder.build(asset: asset, project: project, settings: settings)
                try await Exporter.export(b, format: format, resolution: resolution, to: url) { p in
                    Task { @MainActor in self.exportProgress = p }
                }
                exportedURL = url
            } catch {
                errorMessage = "내보내지 못했습니다: \(error.localizedDescription)"
            }
            exportProgress = nil
        }
    }

    func revealExport() {
        if let exportedURL { NSWorkspace.shared.activateFileViewerSelecting([exportedURL]) }
    }
}
