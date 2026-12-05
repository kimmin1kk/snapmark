import AppKit
import SnapmarkCore

/// 녹화 대상: 오버레이에서 고른 화면·영역·창
struct RecordTarget {
    let displayID: CGDirectDisplayID
    /// 디스플레이의 전역 CG 좌표 (포인트)
    let displayFrame: CGRect
    /// 녹화할 영역, 디스플레이 로컬 포인트 (y 아래)
    let rect: CGRect
    /// 창을 클릭했으면 그 창 (창만 따라 녹화)
    let windowID: CGWindowID?
}

/// 녹화 폴더 하나 = 녹화 파일 + 커서 기록 + 편집 상태
///   <녹화 저장 위치, 기본 ~/Movies/Snapmark>/Snapmark 2026-12-03 14.22.10/
///     recording.mov   원본 녹화
///     cursor.json     커서 위치와 클릭
///     project.json    자르기·확대·꾸미기
enum RecordingStore {
    /// 녹화 폴더: 기본 ~/Movies/Snapmark, 메뉴의 저장 위치에서 바꿀 수 있다
    static var root: URL { SaveLocation.recordings.url }

    /// prefix: 녹화는 "Snapmark", 녹화 없이 새로 만든 편집은 "Snapmark Edit"
    static func newFolder(prefix: String = "Snapmark") throws -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let base = "\(prefix) \(formatter.string(from: Date()))"
        var url = root.appendingPathComponent(base, isDirectory: true)
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = root.appendingPathComponent("\(base) (\(n))", isDirectory: true)
            n += 1
        }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// 저장 위치에 있는 녹화·편집 폴더, 최근에 고친 것부터
    static func recent(limit: Int = 8) -> [URL] {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                                      options: [.skipsHiddenFiles]) else { return [] }
        func modified(_ folder: URL) -> Date {
            let files = [projectURL(in: folder), recordingURL(in: folder), folder]
            return files.compactMap { (try? fm.attributesOfItem(atPath: $0.path))?[.modificationDate] as? Date }.max() ?? .distantPast
        }
        return items.filter(isRecordingFolder)
            .map { ($0, modified($0)) }
            .sorted { $0.1 > $1.1 }
            .prefix(limit).map(\.0)
    }

    static func recordingURL(in folder: URL) -> URL { folder.appendingPathComponent("recording.mov") }
    static func cursorURL(in folder: URL) -> URL { folder.appendingPathComponent("cursor.json") }
    static func projectURL(in folder: URL) -> URL { folder.appendingPathComponent("project.json") }

    /// 녹화 폴더(recording.mov)이거나, 직접 만든 편집 폴더(project.json)면 편집기로 열 수 있다
    static func isRecordingFolder(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: recordingURL(in: url).path)
            || FileManager.default.fileExists(atPath: projectURL(in: url).path)
    }

    static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func save<T: Encodable>(_ value: T, to url: URL) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(value) { try? data.write(to: url, options: .atomic) }
    }
}
