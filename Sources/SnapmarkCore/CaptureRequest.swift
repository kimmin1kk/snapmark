import CoreGraphics
import Foundation

/// 명령줄 스틸 캡처(`Snapmark --capture …`)에서 읽은 요청
public struct CaptureRequest: Equatable {
    public enum Target: Equatable {
        case window(UInt32)
        /// 조건에 맞는 창 가운데 맨 앞 창
        case match(WindowQuery)
        /// 전역 좌표 (포인트, 주 화면 왼쪽 위 원점)
        case region(CGRect)
    }

    public let target: Target
    public let out: String

    public init(target: Target, out: String) {
        self.target = target
        self.out = out
    }

    public static func parse(_ args: [String]) throws -> CaptureRequest {
        let options = try CommandOptions(args, command: "--capture",
                                         valued: ["--window", "--pid", "--app", "--title", "--region", "--out"])
        guard let out = options["--out"] else { throw CommandUsageError("--capture needs --out <file.png>") }
        guard out.lowercased().hasSuffix(".png") else { throw CommandUsageError("--out must end in .png") }

        let query = try WindowQuery(options)
        let kinds = [options["--window"] != nil, options["--region"] != nil, !query.isEmpty].filter { $0 }.count
        guard kinds == 1 else {
            throw CommandUsageError("--capture needs exactly one of --window <id>, --region <x,y,w,h>, or --app/--pid/--title")
        }
        if let text = options["--window"] {
            guard let id = UInt32(text), id > 0 else { throw CommandUsageError("--window needs a window id from --list-windows, got \(text)") }
            return CaptureRequest(target: .window(id), out: out)
        }
        if let text = options["--region"] {
            let parts = text.split(separator: ",", omittingEmptySubsequences: false)
                .map { Double($0.trimmingCharacters(in: .whitespaces)) }
            let n = parts.compactMap { $0 }.filter(\.isFinite)
            guard parts.count == 4, n.count == 4, n[2] >= 1, n[3] >= 1 else {
                throw CommandUsageError("--region needs x,y,width,height in points, got \(text)")
            }
            return CaptureRequest(target: .region(CGRect(x: n[0], y: n[1], width: n[2], height: n[3])), out: out)
        }
        return CaptureRequest(target: .match(query), out: out)
    }
}

/// 창 고르기 조건. 준 조건을 모두 만족해야 한다
public struct WindowQuery: Equatable {
    public var pid: Int32?
    /// 번들 ID (대소문자 무시)
    public var app: String?
    /// 창 제목에 들어 있는 글자 (대소문자 무시)
    public var title: String?

    public init(pid: Int32? = nil, app: String? = nil, title: String? = nil) {
        self.pid = pid
        self.app = app
        self.title = title
    }

    init(_ options: CommandOptions) throws {
        if let text = options["--pid"] {
            guard let pid = Int32(text), pid > 0 else { throw CommandUsageError("--pid needs a process id, got \(text)") }
            self.pid = pid
        }
        app = options["--app"]
        title = options["--title"]
    }

    public var isEmpty: Bool { pid == nil && app == nil && title == nil }

    public func matches(pid: Int32, bundleID: String?, title: String?) -> Bool {
        if let want = self.pid, want != pid { return false }
        if let want = app, bundleID?.caseInsensitiveCompare(want) != .orderedSame { return false }
        if let want = self.title, title?.localizedCaseInsensitiveContains(want) != true { return false }
        return true
    }
}

/// 명령줄 창 목록(`Snapmark --list-windows …`)에서 읽은 요청
public struct WindowListRequest: Equatable {
    public let query: WindowQuery
    public let json: Bool

    public static func parse(_ args: [String]) throws -> WindowListRequest {
        let options = try CommandOptions(args, command: "--list-windows", valued: ["--pid", "--app", "--title"], flags: ["--json"])
        return WindowListRequest(query: try WindowQuery(options), json: options.has("--json"))
    }
}

public struct CommandUsageError: LocalizedError, Equatable {
    public let message: String
    init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// `--이름 값` 꼴 인자. 모르는 옵션은 조용히 넘기지 않고 오류로 알린다
struct CommandOptions {
    private var values: [String: String] = [:]
    private var present: Set<String> = []

    /// args[0]은 실행 파일 경로
    init(_ args: [String], command: String, valued: Set<String>, flags: Set<String> = []) throws {
        var i = 1
        while i < args.count {
            let name = args[i]
            i += 1
            if name == command { continue }
            guard valued.contains(name) || flags.contains(name) else {
                throw CommandUsageError("unknown option for \(command): \(name)")
            }
            guard present.insert(name).inserted else { throw CommandUsageError("\(name) is given twice") }
            if valued.contains(name) {
                guard i < args.count, !args[i].isEmpty, !args[i].hasPrefix("--") else { throw CommandUsageError("\(name) needs a value") }
                values[name] = args[i]
                i += 1
            }
        }
    }

    subscript(name: String) -> String? { values[name] }
    func has(_ name: String) -> Bool { present.contains(name) }
}
