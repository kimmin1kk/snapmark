import AVFoundation
import SnapmarkCore

/// 개발용: 녹화 폴더 하나를 편집기와 같은 경로로 합성해 MP4와 GIF로 내보낸다.
///   Snapmark --render-check <녹화 폴더>
/// 녹화 없이(화면 기록 권한 없이) 합성·내보내기를 끝까지 확인할 때 쓴다
@available(macOS 26.0, *)
enum RenderCheck {
    static func run(folder: URL) async -> Int32 {
        guard let project = RecordingStore.load(VideoProject.self, from: RecordingStore.projectURL(in: folder)) else {
            print("Couldn't read project.json")
            return 1
        }
        do {
            let settings = RenderSettings(project: project, images: MediaLoader.images(for: project, folder: folder),
                                          cursors: MediaLoader.cursors(for: project, folder: folder))
            let built = try await CompositionBuilder.build(project: project, folder: folder, settings: settings)
            print("composition: \(String(format: "%.2f", built.composition.duration.seconds))s (expected \(String(format: "%.2f", project.outputDuration))s), canvas \(Int(built.renderSize.width))x\(Int(built.renderSize.height))")
            for format in [ExportFormat.h264, .gif] {
                let url = folder.appendingPathComponent("check.\(format.fileExtension)")
                try await Exporter.export(built, format: format, resolution: .original, to: url) { _ in }
                let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
                print("exported \(url.lastPathComponent): \(size) bytes")
            }
            return 0
        } catch {
            print("failed: \(error)")
            return 1
        }
    }
}
