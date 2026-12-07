import AVFoundation
import AppKit
import Observation
import ScreenCaptureKit
import SnapmarkCore

/// 녹화 시간: 일시정지한 시간은 빼고 센다 (녹화 막대·메뉴 막대 타이머가 같이 본다)
@MainActor
@Observable
final class RecordingClock {
    let start = Date()
    private(set) var pausedAt: Date?
    private(set) var pausedTotal: TimeInterval = 0

    var isPaused: Bool { pausedAt != nil }

    func elapsed(at now: Date = Date()) -> TimeInterval {
        let pausedNow = pausedAt.map { now.timeIntervalSince($0) } ?? 0
        return max(0, now.timeIntervalSince(start) - pausedTotal - pausedNow)
    }

    func pause() { if pausedAt == nil { pausedAt = Date() } }

    func resume() {
        guard let p = pausedAt else { return }
        pausedTotal += Date().timeIntervalSince(p)
        pausedAt = nil
    }
}

/// 화면·영역·창을 파일로 녹화한다 (ScreenCaptureKit의 SCRecordingOutput).
/// 영상 파일에는 시스템 소리를 담고, 마이크는 MicRecorder가 mic.m4a에, 커서 기록은 CursorTracker가 따로 남긴다
/// (편집기에서 시스템 소리와 마이크 볼륨을 따로 조절하려고).
/// SCRecordingOutput에는 일시정지가 없어서, 일시정지하면 그때까지를 조각 파일로 끊고 계속하면 새 조각에 녹화한다.
/// 멈추면 조각들을 다시 인코딩하지 않고(passthrough) 이어 붙여 recording.mov 하나로 만든다
@available(macOS 26.0, *)
@MainActor
final class ScreenRecorder: NSObject, SCRecordingOutputDelegate {
    enum RecorderError: LocalizedError {
        case displayNotFound
        var errorDescription: String? { L("녹화할 화면을 찾지 못했습니다.", "Couldn't find the display to record.") }
    }

    let folder: URL
    let clock = RecordingClock()
    private let target: RecordTarget
    private let tracker: CursorTracker
    /// 마이크를 켰고 권한이 있으면 있다
    private var mic: MicRecorder?
    /// 카메라를 켰고 권한·카메라가 있으면 있다
    private var camera: CameraRecorder?
    private var redrawCursor = false
    /// 녹화 화면의 픽셀/포인트 배율 (다시 그리는 커서 크기용)
    private var pixelScale = 2.0
    private var stream: SCStream?
    private var output: SCRecordingOutput?
    private var segments: [URL] = []
    /// 아직 파일 마무리가 안 끝난 조각 수
    private var unfinished = 0
    private var stopping = false
    private var discarding = false
    private var finalized = false
    private var trackerStarted = false

    var isPaused: Bool { clock.isPaused }
    /// 카메라를 찍고 있으면 그 세션 (녹화 중 미리보기)
    var cameraSession: AVCaptureSession? { camera?.session }

    /// 화면이 잠겨 저절로 일시정지했을 때 (true) 와 잠금이 풀려 저절로 이어 갈 때 (false) 불린다
    var onLockPause: ((Bool) -> Void)?
    /// 잠금이 풀리면 저절로 이어서 녹화한다 (지켜보는 사람이 없는 콘티 녹화)
    var resumesAfterUnlock = false
    /// 잠금 때문에 쉬는 중인지 (사용자가 직접 멈춘 것과 구분한다)
    private(set) var pausedForLock = false
    /// 녹화하는 동안 화면이 꺼지거나 화면 보호기가 켜지지 않게 잡아 둔다
    private var awake: NSObjectProtocol?
    private var lockObservers: [NSObjectProtocol] = []

    /// 녹화가 끝나고 파일과 기록이 저장되면 폴더를 넘긴다 (버렸으면 CancellationError)
    var onFinished: ((Result<URL, Error>) -> Void)?

    init(target: RecordTarget, folder: URL) {
        self.target = target
        self.folder = folder
        self.tracker = CursorTracker(target: target)
    }

    /// includeSelf: Snapmark 자신의 창도 녹화한다 (콘티 실행기가 Snapmark 화면을 찍을 때)
    /// redrawCursor: 커서를 영상에 넣지 않고 위치만 기록한다 (편집기가 다시 그린다)
    func start(microphone: Bool, camera useCamera: Bool = false, redrawCursor: Bool = false, includeSelf: Bool = false) async throws {
        self.redrawCursor = redrawCursor
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let config = SCStreamConfiguration()
        let filter: SCContentFilter

        if let id = target.windowID, let window = content.windows.first(where: { $0.windowID == id }) {
            filter = SCContentFilter(desktopIndependentWindow: window)
            let scale = CGFloat(filter.pointPixelScale)
            pixelScale = Double(scale)
            config.width = Self.even(filter.contentRect.width * scale)
            config.height = Self.even(filter.contentRect.height * scale)
        } else {
            guard let display = content.displays.first(where: { $0.displayID == target.displayID }) else {
                throw RecorderError.displayNotFound
            }
            // Snapmark 자신의 창(녹화 테두리·막대, 편집기)은 녹화에서 뺀다
            let me = includeSelf ? [] : content.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
            filter = SCContentFilter(display: display, excludingApplications: me, exceptingWindows: [])
            let scale = CGFloat(filter.pointPixelScale)
            pixelScale = Double(scale)
            config.sourceRect = target.rect
            config.width = Self.even(target.rect.width * scale)
            config.height = Self.even(target.rect.height * scale)
        }
        config.showsCursor = !redrawCursor
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        config.queueDepth = 6
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        // 마이크는 영상 파일에 섞지 않고 따로 녹음한다
        config.captureMicrophone = false
        if microphone {
            let recorder = MicRecorder(folder: folder)
            if await recorder.prepare() { mic = recorder }
        }
        if useCamera {
            let recorder = CameraRecorder(folder: folder)
            if await recorder.prepare() { camera = recorder }
        }

        let stream = SCStream(filter: filter, configuration: config, delegate: nil)
        let output = makeSegmentOutput()
        do {
            try stream.addRecordingOutput(output)
            try await stream.startCapture()
        } catch {
            await camera?.stop()
            throw error
        }
        self.stream = stream
        self.output = output
        keepAwake()
    }

    // MARK: - 화면 잠금

    /// 녹화 중에는 화면이 꺼지지 않게 하고, 그래도 잠기면(직접 잠그거나 화면 보호기) 잠금 화면이 찍히지 않게 쉰다
    private func keepAwake() {
        awake = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated],
                                                      reason: "Recording the screen")
        let center = DistributedNotificationCenter.default()
        for name in ["com.apple.screenIsLocked", "com.apple.screensaver.didstart"] {
            lockObservers.append(center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.screenLocked() }
            })
        }
        for name in ["com.apple.screenIsUnlocked", "com.apple.screensaver.didstop"] {
            lockObservers.append(center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.screenUnlocked() }
            })
        }
        lockObservers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenLocked() }
        })
    }

    private func releaseAwake() {
        if let awake { ProcessInfo.processInfo.endActivity(awake) }
        awake = nil
        for o in lockObservers {
            DistributedNotificationCenter.default().removeObserver(o)
            NSWorkspace.shared.notificationCenter.removeObserver(o)
        }
        lockObservers.removeAll()
    }

    private func screenLocked() {
        guard !stopping, !isPaused else { return }
        pause()
        pausedForLock = true
        onLockPause?(true)
    }

    private func screenUnlocked() {
        guard pausedForLock, !stopping else { return }
        pausedForLock = false
        guard resumesAfterUnlock else { return }   // 직접 녹화는 사용자가 다시 누를 때까지 쉰다
        resume()
        onLockPause?(false)
    }

    /// 다음 조각 파일로 녹화하는 출력
    private func makeSegmentOutput() -> SCRecordingOutput {
        let url = folder.appendingPathComponent("segment-\(segments.count + 1).mov")
        segments.append(url)
        unfinished += 1
        let config = SCRecordingOutputConfiguration()
        config.outputURL = url
        config.outputFileType = .mov
        config.videoCodecType = .h264
        return SCRecordingOutput(configuration: config, delegate: self)
    }

    // MARK: - 일시정지 / 계속 / 멈추기

    /// 지금 조각을 마무리하고 쉰다 (화면 캡처는 계속 켜 둔다)
    func pause() {
        guard !isPaused, !stopping, let stream, let output else { return }
        clock.pause()
        tracker.pause()
        mic?.pause()
        camera?.pause()
        try? stream.removeRecordingOutput(output)
        self.output = nil
    }

    /// 새 조각에 이어서 녹화한다
    func resume() {
        guard isPaused, !stopping, let stream else { return }
        let output = makeSegmentOutput()
        do {
            try stream.addRecordingOutput(output)
            self.output = output
            clock.resume()
        } catch {
            unfinished -= 1
            segments.removeLast()
            report(.failure(error))
        }
    }

    func togglePause() {
        pausedForLock = false
        isPaused ? resume() : pause()
    }

    func stop() {
        guard !stopping else { return }
        stopping = true
        releaseAwake()
        tracker.stop()
        mic?.stop()
        if let stream { Task { try? await stream.stopCapture() } }
        finalizeIfDone()
        // 안전장치: 조각 마무리 알림이 5초 안에 다 오지 않으면, 이미 쓰인 파일로 마무리한다
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self, !self.finalized else { return }
            self.unfinished = 0
            self.finalizeIfDone()
        }
    }

    /// 녹화를 버린다: 멈추고 폴더를 지운 뒤 CancellationError로 끝낸다
    func discard() {
        discarding = true
        stop()
    }

    /// H.264는 가로세로가 짝수여야 한다
    private static func even(_ v: CGFloat) -> Int { max(2, Int(v.rounded()) & ~1) }

    // MARK: - SCRecordingOutputDelegate (아무 스레드에서나 불린다)

    nonisolated func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in
            if self.trackerStarted { self.tracker.resume() } else { self.tracker.start(); self.trackerStarted = true }
            // 커서 기록과 같은 순간에 마이크도 시작·계속한다 (영상과 시간이 맞게)
            self.mic?.record()
            self.camera?.record()
        }
    }

    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor in
            self.tracker.stop()
            self.mic?.stop()
            await self.camera?.stop()
            self.report(.failure(error))
        }
    }

    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in
            self.unfinished = max(0, self.unfinished - 1)
            self.finalizeIfDone()
        }
    }

    // MARK: - 마무리

    /// 멈추기를 눌렀고 모든 조각 파일이 마무리됐으면 하나로 합치고 저장한다
    private func finalizeIfDone() {
        guard stopping, unfinished == 0, !finalized else { return }
        finalized = true
        Task { @MainActor in
            await camera?.stop()
            if discarding {
                try? FileManager.default.removeItem(at: folder)
                report(.failure(CancellationError()))
                return
            }
            do {
                try await mergeSegments()
                await saveSidecars()
                report(.success(folder))
            } catch {
                report(.failure(error))
            }
        }
    }

    private func report(_ result: Result<URL, Error>) {
        onFinished?(result)
        onFinished = nil
    }

    /// 조각들을 recording.mov 하나로 잇는다 (하나면 이름만 바꾼다)
    private func mergeSegments() async throws {
        let dest = RecordingStore.recordingURL(in: folder)
        let files = segments.filter { FileManager.default.fileExists(atPath: $0.path) }
        if files.count == 1 {
            try FileManager.default.moveItem(at: files[0], to: dest)
            return
        }
        let composition = AVMutableComposition()
        var video: AVMutableCompositionTrack?
        var audio: [AVMutableCompositionTrack] = []
        var cursor = CMTime.zero
        for url in files {
            let asset = AVURLAsset(url: url)
            let duration = try await asset.load(.duration)
            guard duration > .zero else { continue }
            let range = CMTimeRange(start: .zero, duration: duration)
            if let track = try await asset.loadTracks(withMediaType: .video).first {
                if video == nil { video = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) }
                try video?.insertTimeRange(range, of: track, at: cursor)
            }
            for (k, track) in try await asset.loadTracks(withMediaType: .audio).enumerated() {
                while audio.count <= k {
                    audio.append(composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!)
                }
                try? audio[k].insertTimeRange(range, of: track, at: cursor)
            }
            cursor = cursor + duration
        }
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try await session.export(to: dest, as: .mov)
        for url in files { try? FileManager.default.removeItem(at: url) }
    }

    /// 커서 기록과 첫 편집 상태(자동 확대 포함)를 저장한다
    private func saveSidecars() async {
        var track = tracker.track
        track.scale = pixelScale
        RecordingStore.save(track, to: RecordingStore.cursorURL(in: folder))
        let asset = AVURLAsset(url: RecordingStore.recordingURL(in: folder))
        let duration = max((try? await asset.load(.duration).seconds) ?? 0, 0.1)
        var size = CGSize(width: 1920, height: 1080)
        if let track = try? await asset.loadTracks(withMediaType: .video).first,
           let natural = try? await track.load(.naturalSize) { size = natural }
        let hasAudio = !((try? await asset.loadTracks(withMediaType: .audio)) ?? []).isEmpty
        var project = VideoProject.recording(duration: duration, width: size.width, height: size.height, hasAudio: hasAudio,
                                             name: L("녹화", "Recording"))
        project.zooms = Zoom.autoSegments(from: tracker.track.clicks, duration: duration)
        if let mic, mic.hasRecording { project.assets[0].micPath = MicRecorder.fileName }
        if let camera, camera.hasRecording {
            project.assets[0].cameraPath = CameraRecorder.fileName
            project.assets[0].cameraOffset = camera.offset
        }
        if redrawCursor { project.assets[0].cursorOverlay = true }
        RecordingStore.save(project, to: RecordingStore.projectURL(in: folder))
    }
}
