import AVFoundation
import QuartzCore

/// 카메라를 녹화와 따로 camera.mov에 찍는다. 편집기가 화면 위에 작은 창으로 얹고, 크기·위치·모양을 나중에 바꿀 수 있게 나눠 둔다.
/// MicRecorder처럼 화면 녹화의 시작·일시정지·계속과 같은 순간에 맞춰 부른다 (일시정지한 구간은 파일에 들어가지 않는다).
/// 카메라는 켜지는 데 시간이 걸려서, 화면 녹화보다 늦게 시작한 만큼을 offset으로 남긴다
@MainActor
final class CameraRecorder: NSObject {
    static let fileName = "camera.mov"

    private let box = SessionBox()
    /// 녹화하는 동안 보여 줄 미리보기용
    var session: AVCaptureSession { box.session }
    private(set) var url: URL
    /// 화면 녹화가 시작한 순간 (CACurrentMediaTime)
    private var screenStart: Double?
    /// 카메라 파일이 화면 녹화보다 늦게 시작한 시간 (초)
    private(set) var offset: Double = 0
    private var started = false
    private var finish: CheckedContinuation<Void, Never>?
    private var finished = false

    init(folder: URL) {
        url = folder.appendingPathComponent(Self.fileName)
    }

    /// 카메라 권한이 있으면 세션을 켜 둔다 (녹화가 시작되면 바로 찍을 수 있게). 권한이 없거나 카메라가 없으면 false
    func prepare() async -> Bool {
        guard await AVCaptureDevice.requestAccess(for: .video),
              let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        let session = box.session, output = box.output
        session.beginConfiguration()
        if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
        guard session.canAddInput(input), session.canAddOutput(output) else { session.commitConfiguration(); return false }
        session.addInput(input)
        session.addOutput(output)
        session.commitConfiguration()
        await box.start()
        return session.isRunning
    }

    /// 처음 시작과 일시정지 뒤 계속 모두 이걸로 (같은 파일에 이어서 찍힌다)
    func record() {
        if !started {
            started = true
            screenStart = CACurrentMediaTime()
            try? FileManager.default.removeItem(at: url)
            box.output.startRecording(to: url, recordingDelegate: self)
        } else if box.output.isRecordingPaused {
            box.output.resumeRecording()
        }
    }

    func pause() {
        if box.output.isRecording, !box.output.isRecordingPaused { box.output.pauseRecording() }
    }

    /// 찍기를 멈추고 파일이 다 쓰일 때까지 기다린다 (5초가 넘으면 그냥 넘어간다)
    func stop() async {
        defer { box.stop() }
        guard started, box.output.isRecording, !finished else { return }
        box.output.stopRecording()
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            finish = c
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(5))
                self?.resumeFinish()
            }
        }
    }

    private func resumeFinish() {
        finished = true
        finish?.resume()
        finish = nil
    }

    /// 찍힌 파일이 있는지 (권한이 없었거나 바로 멈췄으면 없다)
    var hasRecording: Bool {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        return size > 0
    }
}

extension CameraRecorder: AVCaptureFileOutputRecordingDelegate {
    nonisolated func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        let now = CACurrentMediaTime()
        Task { @MainActor in
            if let start = self.screenStart { self.offset = max(0, now - start) }
        }
    }

    nonisolated func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                                from connections: [AVCaptureConnection], error: Error?) {
        Task { @MainActor in self.resumeFinish() }
    }
}

/// 캡처 세션은 시작·멈춤이 오래 걸려 메인 스레드 밖에서 부른다
private final class SessionBox: @unchecked Sendable {
    let session = AVCaptureSession()
    let output = AVCaptureMovieFileOutput()
    private let queue = DispatchQueue(label: "dev.snapmark.camera")

    func start() async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            queue.async { self.session.startRunning(); c.resume() }
        }
    }

    func stop() {
        queue.async { if self.session.isRunning { self.session.stopRunning() } }
    }
}
