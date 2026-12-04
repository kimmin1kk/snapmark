import AVFoundation
import AppKit
import ScreenCaptureKit
import SnapmarkCore

/// 화면·영역·창을 파일로 녹화한다 (ScreenCaptureKit의 SCRecordingOutput).
/// 시스템 소리와 마이크를 함께 담고, 커서 기록은 CursorTracker가 따로 남긴다
@available(macOS 26.0, *)
@MainActor
final class ScreenRecorder: NSObject, SCRecordingOutputDelegate {
    enum RecorderError: LocalizedError {
        case displayNotFound
        var errorDescription: String? { "녹화할 화면을 찾지 못했습니다." }
    }

    let folder: URL
    private let target: RecordTarget
    private let tracker: CursorTracker
    private var stream: SCStream?
    private var output: SCRecordingOutput?
    private(set) var startedAt: Date?

    /// 녹화가 끝나고 파일과 기록이 저장되면 폴더를 넘긴다
    var onFinished: ((Result<URL, Error>) -> Void)?

    init(target: RecordTarget, folder: URL) {
        self.target = target
        self.folder = folder
        self.tracker = CursorTracker(target: target)
    }

    func start(microphone: Bool) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let config = SCStreamConfiguration()
        let filter: SCContentFilter

        if let id = target.windowID, let window = content.windows.first(where: { $0.windowID == id }) {
            filter = SCContentFilter(desktopIndependentWindow: window)
            let scale = CGFloat(filter.pointPixelScale)
            config.width = Self.even(filter.contentRect.width * scale)
            config.height = Self.even(filter.contentRect.height * scale)
        } else {
            guard let display = content.displays.first(where: { $0.displayID == target.displayID }) else {
                throw RecorderError.displayNotFound
            }
            // Snapmark 자신의 창(편집기 등)은 녹화에서 뺀다
            let me = content.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
            filter = SCContentFilter(display: display, excludingApplications: me, exceptingWindows: [])
            let scale = CGFloat(filter.pointPixelScale)
            config.sourceRect = target.rect
            config.width = Self.even(target.rect.width * scale)
            config.height = Self.even(target.rect.height * scale)
        }
        config.showsCursor = true
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        config.queueDepth = 6
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.captureMicrophone = microphone

        let recordingConfig = SCRecordingOutputConfiguration()
        recordingConfig.outputURL = RecordingStore.recordingURL(in: folder)
        recordingConfig.outputFileType = .mov
        recordingConfig.videoCodecType = .h264
        let output = SCRecordingOutput(configuration: recordingConfig, delegate: self)

        let stream = SCStream(filter: filter, configuration: config, delegate: nil)
        try stream.addRecordingOutput(output)
        try await stream.startCapture()
        self.stream = stream
        self.output = output
    }

    func stop() {
        tracker.stop()
        guard let stream else { return }
        Task { try? await stream.stopCapture() }
    }

    /// 녹화를 버린다: 멈추고 폴더를 지운 뒤 CancellationError로 끝낸다
    private var discarding = false
    func discard() {
        discarding = true
        stop()
    }

    /// H.264는 가로세로가 짝수여야 한다
    private static func even(_ v: CGFloat) -> Int { max(2, Int(v.rounded()) & ~1) }

    // MARK: - SCRecordingOutputDelegate (아무 스레드에서나 불린다)

    nonisolated func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in
            self.startedAt = Date()
            self.tracker.start()
        }
    }

    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor in
            self.tracker.stop()
            self.onFinished?(.failure(error))
            self.onFinished = nil
        }
    }

    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor in
            if self.discarding {
                try? FileManager.default.removeItem(at: self.folder)
                self.onFinished?(.failure(CancellationError()))
            } else {
                await self.saveSidecars()
                self.onFinished?(.success(self.folder))
            }
            self.onFinished = nil
        }
    }

    /// 커서 기록과 첫 편집 상태(자동 확대 포함)를 저장한다
    private func saveSidecars() async {
        RecordingStore.save(tracker.track, to: RecordingStore.cursorURL(in: folder))
        let asset = AVURLAsset(url: RecordingStore.recordingURL(in: folder))
        let duration = max((try? await asset.load(.duration).seconds) ?? 0, 0.1)
        var size = CGSize(width: 1920, height: 1080)
        if let track = try? await asset.loadTracks(withMediaType: .video).first,
           let natural = try? await track.load(.naturalSize) { size = natural }
        let hasAudio = !((try? await asset.loadTracks(withMediaType: .audio)) ?? []).isEmpty
        var project = VideoProject.recording(duration: duration, width: size.width, height: size.height, hasAudio: hasAudio)
        project.zooms = Zoom.autoSegments(from: tracker.track.clicks, duration: duration)
        RecordingStore.save(project, to: RecordingStore.projectURL(in: folder))
    }
}
