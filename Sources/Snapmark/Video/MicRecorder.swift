import AVFoundation

/// 마이크를 녹화와 따로 mic.m4a에 녹음한다. 편집기에서 시스템 소리와 볼륨을 따로 조절하려고 나눠 둔다.
/// 화면 녹화의 시작·일시정지·계속과 같은 순간에 맞춰 부른다 (일시정지한 구간은 파일에 들어가지 않는다)
@MainActor
final class MicRecorder {
    static let fileName = "mic.m4a"

    private var recorder: AVAudioRecorder?
    private(set) var url: URL

    init(folder: URL) {
        url = folder.appendingPathComponent(Self.fileName)
    }

    /// 마이크 권한이 있으면 녹음을 준비한다. 권한이 없거나 실패하면 false (녹화는 소리 없이 계속)
    func prepare() async -> Bool {
        guard await AVCaptureDevice.requestAccess(for: .audio) else { return false }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 128_000,
        ]
        guard let r = try? AVAudioRecorder(url: url, settings: settings), r.prepareToRecord() else { return false }
        recorder = r
        return true
    }

    /// 처음 시작과 일시정지 뒤 계속 모두 이걸로 (같은 파일에 이어서 녹음된다)
    func record() { _ = recorder?.record() }
    func pause() { recorder?.pause() }

    func stop() {
        recorder?.stop()
        recorder = nil
    }

    /// 녹음된 파일이 있는지 (권한이 없었거나 바로 멈췄으면 없다)
    var hasRecording: Bool {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        return size > 0
    }
}
