import AppKit
import SnapmarkCore

/// 편집 폴더(project.json)를 화면 없이 영상으로 내보낸다. AI가 편집 내용을 직접 써서 렌더링할 때 쓴다.
///   Snapmark --export <폴더> [--preset youtube|shorts|messenger|gif] [--format mp4|hevc|gif] [--resolution original|1080p|720p] [--out <파일>]
///   --preset은 형식·해상도(와 유튜브·쇼츠는 화면 비율)를 한 번에 정하고, 함께 준 --format·--resolution이 그 위에 덮어쓴다
@available(macOS 26.0, *)
@MainActor
enum ProjectExport {
    static func run(args: [String]) async -> Int32 {
        guard let i = args.firstIndex(of: "--export"), i + 1 < args.count else { return 1 }
        let folder = URL(fileURLWithPath: (args[i + 1] as NSString).expandingTildeInPath, isDirectory: true)
        func value(_ flag: String) -> String? {
            guard let j = args.firstIndex(of: flag), j + 1 < args.count else { return nil }
            return args[j + 1]
        }
        let preset = value("--preset").flatMap(ExportPreset.init(rawValue:))
        if let name = value("--preset"), preset == nil {
            print("unknown --preset \(name): use youtube, shorts, messenger or gif")
            return 1
        }
        let format: ExportFormat = switch value("--format") {
        case "gif": .gif
        case "hevc": .hevc
        case "mp4": .h264
        default: preset?.format ?? .h264
        }
        let resolution: ExportResolution = switch value("--resolution") {
        case "1080p": .p1080
        case "720p": .p720
        case "original": .original
        default: preset?.resolution ?? .original
        }
        guard let loaded = RecordingStore.load(VideoProject.self, from: RecordingStore.projectURL(in: folder)) else {
            print("could not read \(RecordingStore.projectURL(in: folder).path)")
            return 1
        }
        var project = await MediaLoader.fillMissingInfo(loaded, folder: folder)
        if let aspect = preset?.aspect { project.aspect = aspect }
        let out = value("--out").map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
            ?? folder.appendingPathComponent("export.\(format.fileExtension)")
        do {
            let settings = RenderSettings(project: project, images: MediaLoader.images(for: project, folder: folder),
                                          cursors: MediaLoader.cursors(for: project, folder: folder))
            let built = try await CompositionBuilder.build(project: project, folder: folder, settings: settings,
                                                           shortSide: resolution.shortSide)
            let light = ExportPreset.matching(format: format, resolution: resolution, aspect: project.aspect)?.light ?? false
            try await Exporter.export(built, format: format, resolution: resolution, light: light, to: out) { _ in }
            print("exported \(out.path) (\(Int(built.renderSize.width))x\(Int(built.renderSize.height)), \(String(format: "%.2f", project.outputDuration))s)")
            return 0
        } catch {
            print("export failed: \(error)")
            return 1
        }
    }
}

/// 편집 폴더의 말을 받아써 자동 자막을 project.json에 넣는다.
///   Snapmark --captions <폴더> [--lang en|ko|...]
@available(macOS 26.0, *)
@MainActor
enum ProjectCaptions {
    static func run(args: [String]) async -> Int32 {
        guard let i = args.firstIndex(of: "--captions"), i + 1 < args.count else { return 1 }
        let folder = URL(fileURLWithPath: (args[i + 1] as NSString).expandingTildeInPath, isDirectory: true)
        let lang = args.firstIndex(of: "--lang").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
            ?? (AppLanguage.isKorean ? "ko-KR" : "en-US")
        let url = RecordingStore.projectURL(in: folder)
        guard let loaded = RecordingStore.load(VideoProject.self, from: url) else {
            print("could not read \(url.path)")
            return 1
        }
        do {
            let project = await MediaLoader.fillMissingInfo(loaded, folder: folder)
            let lines = try await SpeechCaptioner.lines(for: project, folder: folder, locale: Locale(identifier: lang)) { print($0) }
            var captioned = project
            SpeechCaptioner.apply(lines, to: &captioned)
            RecordingStore.save(captioned, to: url)
            for t in captioned.texts where t.isAutoCaption {
                print(String(format: "%6.2f–%6.2f  %@", t.at, t.end, t.text))
            }
            return 0
        } catch {
            print("captions failed: \(error.localizedDescription)")
            return 1
        }
    }
}

