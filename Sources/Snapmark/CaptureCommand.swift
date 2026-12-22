import AppKit
import ScreenCaptureKit
import SnapmarkCore

/// 명령줄 스틸 캡처. 켜져 있는 Snapmark와 상관없이 따로 돌고, 마우스·키보드를 쓰지 않는다.
///   Snapmark --list-windows [--app <번들 ID>] [--pid <PID>] [--title <글자>] [--json]
///   Snapmark --capture (--window <번호> | --app/--pid/--title … | --region x,y,w,h) --out <파일.png>
/// 결과는 표준 출력, 실패 이유는 표준 오류. 종료 코드: 0 성공, 2 옵션, 3 권한, 4 대상 없음, 5 캡처·저장 실패
enum CaptureCommand {
    private struct Failure: Error {
        let code: Int32
        let message: String
    }

    private struct Window: Encodable {
        let id: UInt32
        let pid: Int32
        let app: String
        let bundleID: String?
        let title: String?
        /// 전역 좌표 (포인트)
        let x, y, width, height: Int
    }

    static func capture(args: [String]) async -> Int32 {
        await report {
            let request = try CaptureRequest.parse(args)
            try requirePermission()
            waitForTurn()
            stopIfStuck(after: 10)
            let (image, scale) = try await shoot(request.target)
            let url = URL(fileURLWithPath: (request.out as NSString).expandingTildeInPath)
            try write(image, scale: scale, to: url)
            print("captured \(url.path) (\(image.width)x\(image.height) px)")
        }
    }

    static func list(args: [String]) async -> Int32 {
        await report {
            let request = try WindowListRequest.parse(args)
            // 권한이 없으면 창 제목이 비어서 나오므로 여기서도 확인한다
            try requirePermission()
            let found = windows(request.query)
            if request.json {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
                print(String(decoding: try encoder.encode(found), as: UTF8.self))
            } else {
                print("ID\tPID\tAPP\tBUNDLE ID\tX,Y,W,H\tTITLE")
                for w in found {
                    print([String(w.id), String(w.pid), w.app, w.bundleID ?? "-",
                           "\(w.x),\(w.y),\(w.width),\(w.height)", w.title ?? ""].map(oneLine).joined(separator: "\t"))
                }
            }
        }
    }

    private static func report(_ body: () async throws -> Void) async -> Int32 {
        // 앱을 띄우지 않고 ScreenCaptureKit을 쓰려면 창 서버 연결이 먼저 있어야 한다
        _ = CGMainDisplayID()
        do {
            try await body()
            return 0
        } catch let error as CommandUsageError {
            return fail(2, error.message)
        } catch let error as Failure {
            return fail(error.code, error.message)
        } catch let error as SCStreamError where error.code == .userDeclined {
            // 새로 빌드한 바이너리를 처음 여럿 동시에 돌리면 권한이 있어도 하나쯤 거절될 때가 있다. 다시 부르면 된다
            return fail(noPermission.code, noPermission.message + ". If it is already allowed, run the command again")
        } catch {
            return fail(5, error.localizedDescription)
        }
    }

    private static func fail(_ code: Int32, _ message: String) -> Int32 {
        FileHandle.standardError.write(Data("error: \(message)\n".utf8))
        return code
    }

    private static let noPermission = Failure(code: 3, message: "no Screen Recording permission. Run from a shell, macOS checks the app that runs the command (your terminal or editor), not Snapmark. Allow it in System Settings > Privacy & Security > Screen & System Audio Recording, then reopen that app")

    private static func requirePermission() throws {
        guard !CGPreflightScreenCaptureAccess() else { return }
        CGRequestScreenCaptureAccess()
        throw noPermission
    }

    /// 여러 프로세스가 한꺼번에 ScreenCaptureKit을 부르면 모두 응답 없이 멈출 수 있어 한 번에 하나씩 찍는다.
    /// 잠금은 프로세스가 끝나면 풀린다
    private static func waitForTurn() {
        let path = NSTemporaryDirectory() + "dev.snapmark.capture.lock"
        let lock = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        if lock >= 0 { flock(lock, LOCK_EX) }
    }

    /// 시스템이 응답하지 않아도 부른 쪽이 영원히 기다리지 않게 한다 (메인 큐가 막혀도 돌도록 다른 큐에서)
    private static func stopIfStuck(after seconds: Double) {
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
            exit(fail(5, "macOS did not return the capture within \(Int(seconds)) seconds; try again"))
        }
    }

    private static func shoot(_ target: CaptureRequest.Target) async throws -> (CGImage, CGFloat) {
        switch target {
        case .window(let id):
            return try await shoot(window: id)
        case .match(let query):
            guard let window = windows(query).first else {
                throw Failure(code: 4, message: "no window on screen matches (see --list-windows; minimized windows and other Spaces are not included)")
            }
            return try await shoot(window: window.id)
        case .region(let rect):
            guard let shot = try await Capturer.captureRegion(rect) else {
                throw Failure(code: 4, message: "--region must fit inside one display")
            }
            return shot
        }
    }

    private static func shoot(window id: CGWindowID) async throws -> (CGImage, CGFloat) {
        guard let shot = try await Capturer.captureWindowWithScale(id: id) else {
            throw Failure(code: 4, message: "window \(id) is not on screen (see --list-windows)")
        }
        return shot
    }

    /// 앞쪽 창부터
    private static func windows(_ query: WindowQuery) -> [Window] {
        var bundleIDs: [Int32: String] = [:]
        return WindowList.frontToBack().compactMap { entry in
            let bundleID = bundleIDs[entry.pid] ?? NSRunningApplication(processIdentifier: entry.pid)?.bundleIdentifier
            bundleIDs[entry.pid] = bundleID
            guard query.matches(pid: entry.pid, bundleID: bundleID, title: entry.title) else { return nil }
            return Window(id: entry.id, pid: entry.pid, app: entry.app, bundleID: bundleID, title: entry.title,
                          x: Int(entry.frame.minX), y: Int(entry.frame.minY),
                          width: Int(entry.frame.width), height: Int(entry.frame.height))
        }
    }

    private static func oneLine(_ text: String) -> String {
        text.components(separatedBy: CharacterSet(charactersIn: "\t\r\n")).joined(separator: " ")
    }

    private static func write(_ image: CGImage, scale: CGFloat, to url: URL) throws {
        guard let png = Output.png(image, scale: scale) else { throw Failure(code: 5, message: "cannot encode the image") }
        do { try png.write(to: url, options: .atomic) }
        catch { throw Failure(code: 5, message: "cannot write \(url.path): \(error.localizedDescription)") }
    }
}
