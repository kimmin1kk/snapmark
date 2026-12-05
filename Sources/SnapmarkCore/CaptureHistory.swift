import Foundation

/// 최근 스크린샷 기록. 복사만 하고 저장하지 않은 캡처도 다시 꺼낼 수 있게 PNG로 남기고,
/// 개수가 limit을 넘으면 오래된 것부터 지운다. 파일 이름이 찍은 시각이라 이름순이 곧 시간순이다
public struct CaptureHistory: Sendable {
    public let folder: URL
    public let limit: Int

    public init(folder: URL, limit: Int = 20) {
        self.folder = folder
        self.limit = max(1, limit)
    }

    private static func stem(for date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd-HHmmss-SSS"
        return f.string(from: date)
    }

    /// 찍은 시각 (파일 이름에서 읽는다)
    public static func date(of url: URL) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd-HHmmss-SSS"
        let name = url.deletingPathExtension().lastPathComponent
        return f.date(from: String(name.prefix(19)))
    }

    /// 최근 것이 먼저
    public func entries() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension.lowercased() == "png" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    @discardableResult
    public func add(_ png: Data, date: Date = Date()) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stem = Self.stem(for: date)
        var url = folder.appendingPathComponent("\(stem).png")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(stem)_\(n).png")
            n += 1
        }
        try png.write(to: url, options: .atomic)
        prune()
        return url
    }

    /// limit을 넘는 오래된 기록을 지운다
    public func prune() {
        for url in entries().dropFirst(limit) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    public func clear() {
        for url in entries() {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
