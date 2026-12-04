import AppKit
import ApplicationServices
import SnapmarkCore
import SwiftUI

/// 개발용: 콘티(JSON)대로 화면을 녹화하면서 마우스·키보드를 움직이고, 자막·꾸미기를 입혀 MP4·GIF로 내보낸다.
///   Snapmark --storyboard <콘티.json>
/// AI가 콘티를 쓰고 이 실행기로 홍보 영상을 찍는다. 마우스·키보드를 대신 움직이려면 손쉬운 사용 권한이 필요하다.
/// Snapmark 자신의 창(스크린샷 오버레이, 편집기)도 영상에 나와야 해서 자기 창을 녹화에서 빼지 않는다
///
/// 콘티 예:
/// {
///   "stage": true,                      // 가운데에 데모 무대 창을 띄운다 (좌표를 무대 기준으로 쓸 수 있다)
///   "coords": "stage",                  // "stage"면 좌표가 무대 왼쪽 위 기준, "screen"이면 주 화면 기준 (포인트, y 아래)
///   "region": [x, y, w, h],             // 녹화 영역 (coords 기준). 없으면 주 화면 전체
///   "aspect": "landscape16x9", "look": "styled", "outro": "Made with Snapmark",
///   "steps": [
///     { "caption": "⌥A로 찍고", "zoom": 1.6, "actions": [
///         {"move": [x, y], "seconds": 0.6}, {"keys": "opt+a"}, {"wait": 0.5},
///         {"drag": [[x, y], [x, y]], "seconds": 0.8}, {"click": [x, y]}, {"type": "안녕"}, {"keys": "return"} ] }
///   ]
/// }
struct Storyboard: Decodable {
    struct Step: Decodable {
        var caption: String?
        /// 이 단계 동안 커서를 따라가며 확대 (예: 1.6)
        var zoom: Double?
        var actions: [Action]
    }

    struct Action: Decodable {
        var move: [Double]?
        var click: [Double]?
        var drag: [[Double]]?
        var keys: String?
        var type: String?
        var wait: Double?
        var seconds: Double?
    }

    var stage: Bool?
    /// true면 녹화하지 않고 무대만 dryRunSeconds초 띄운다 (좌표를 정하려고 화면을 찍을 때)
    var dryRun: Bool?
    var dryRunSeconds: Double?
    var coords: String?
    var region: [Double]?
    var aspect: AspectRatio?
    var look: String?
    var outro: String?
    var output: String?
    var steps: [Step]
}

@available(macOS 26.0, *)
@MainActor
final class StoryboardRunner {
    private let board: Storyboard
    private let boardURL: URL
    private var stageWindow: NSWindow?
    private var origin = CGPoint.zero
    private var cursor = CGPoint.zero

    init(url: URL) throws {
        boardURL = url
        board = try JSONDecoder().decode(Storyboard.self, from: Data(contentsOf: url))
    }

    func run() async -> Int32 {
        guard let screen = NSScreen.screens.first(where: { $0.frame.origin == .zero }) ?? NSScreen.main,
              let displayID = screen.displayID else { return 1 }
        let screenSize = screen.frame.size

        // 데모 무대: 화면에서 독·메뉴 막대를 뺀 곳 가운데에 1400×860
        var stageCG: CGRect?
        if board.stage == true {
            let size = CGSize(width: min(1400, screen.visibleFrame.width - 20), height: min(860, screen.visibleFrame.height - 10))
            let v = screen.visibleFrame
            let frame = CGRect(x: v.midX - size.width / 2, y: v.midY - size.height / 2, width: size.width, height: size.height)
            let window = NSWindow(contentRect: frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "Snapmark 데모"
            window.contentView = NSHostingView(rootView: DemoStage())
            window.isReleasedWhenClosed = false
            window.setFrame(frame, display: true)
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            stageWindow = window
            // 콘텐츠 영역 왼쪽 위 (CG 전역 좌표, y 아래)
            let content = window.contentLayoutRect
            origin = CGPoint(x: window.frame.minX + content.minX, y: screenSize.height - window.frame.minY - content.maxY)
            stageCG = CGRect(x: window.frame.minX, y: screenSize.height - window.frame.maxY, width: window.frame.width, height: window.frame.height)
            print("stage window (CG) \(stageCG!), content origin \(origin), content size \(content.size)")
            try? await Task.sleep(for: .seconds(1))
        }
        if board.dryRun == true {
            try? await Task.sleep(for: .seconds(board.dryRunSeconds ?? 8))
            return 0
        }
        // 손쉬운 사용 권한: 없으면 설정 창을 띄우고 멈춘다
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        guard AXIsProcessTrustedWithOptions(options) else {
            print("손쉬운 사용 권한이 필요합니다: 시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용에서 Snapmark를 켜고 다시 실행하세요")
            return 2
        }
        if board.coords != "stage" { origin = .zero }
        cursor = NSEvent.mouseLocationCG(screenHeight: screenSize.height)

        // 녹화 시작
        // 녹화 영역: 콘티에 있으면 그대로, 무대가 있으면 무대 창, 아니면 주 화면 전체
        let rect: CGRect = board.region.map { r in
            CGRect(x: origin.x + r[0], y: origin.y + r[1], width: r[2], height: r[3])
        } ?? stageCG ?? CGRect(origin: .zero, size: screenSize)
        let target = RecordTarget(displayID: displayID, displayFrame: CGDisplayBounds(displayID), rect: rect, windowID: nil)
        let folder: URL
        do { folder = try RecordingStore.newFolder() } catch { print("폴더를 못 만듦: \(error)"); return 1 }
        let recorder = ScreenRecorder(target: target, folder: folder)
        var finished: Result<URL, Error>?
        recorder.onFinished = { finished = $0 }
        do {
            try await recorder.start(microphone: false, includeSelf: true)
        } catch {
            print("녹화를 시작하지 못함: \(error)")
            return 1
        }
        try? await Task.sleep(for: .seconds(0.8))

        // 콘티 도중 편집기 같은 새 창이 뜨면 무대 자리로 옮긴다 (녹화 영역 밖이 찍히지 않게)
        let known = Set(NSApp.windows.map { ObjectIdentifier($0) })
        let stageFrame = stageWindow?.frame
        let keeper = Task { @MainActor in
            while !Task.isCancelled {
                if let stageFrame {
                    for w in NSApp.windows where !known.contains(ObjectIdentifier(w)) && w.isVisible && w.styleMask.contains(.titled)
                        && w.frame != stageFrame {
                        w.setFrame(stageFrame, display: true)
                    }
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        defer { keeper.cancel() }

        // 단계 실행
        var captions: [(String, Double, Double)] = []
        var zooms: [(Double, Double, Double)] = []
        for step in board.steps {
            let start = recorder.clock.elapsed()
            for action in step.actions { await perform(action) }
            try? await Task.sleep(for: .seconds(0.6))
            let end = recorder.clock.elapsed()
            if let c = step.caption { captions.append((c, start, max(end, start + 1.5))) }
            if let z = step.zoom { zooms.append((z, start, end)) }
        }
        if board.outro != nil { try? await Task.sleep(for: .seconds(2.2)) }
        let total = recorder.clock.elapsed()

        recorder.stop()
        while finished == nil { try? await Task.sleep(for: .milliseconds(100)) }
        stageWindow?.orderOut(nil)
        guard case .success = finished else { print("녹화 실패: \(String(describing: finished))"); return 1 }

        // 편집: 꾸미기, 화면 비율, 단계 자막, 확대, 끝맺음
        guard var project = RecordingStore.load(VideoProject.self, from: RecordingStore.projectURL(in: folder)) else { return 1 }
        project.look = board.look == "plain" ? Look() : .styled
        project.aspect = board.aspect ?? .landscape16x9
        project.zooms = zooms.map { ZoomSegment(start: $0.1, end: $0.2, scale: $0.0, followsCursor: true) }
        project.texts = captions.map {
            TextOverlay(text: $0.0, at: $0.1, duration: $0.2 - $0.1, fontName: "AppleSDGothicNeo-Bold", size: 0.055,
                        position: CGPoint(x: 0.5, y: 0.9))
        }
        if let outro = board.outro {
            project.texts.append(TextOverlay(text: outro, at: max(0, total - 2.0), duration: 2.0, fontName: "AppleSDGothicNeo-Bold",
                                             size: 0.075, position: CGPoint(x: 0.5, y: 0.5)))
        }
        RecordingStore.save(project, to: RecordingStore.projectURL(in: folder))

        let out = board.output.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath, isDirectory: true) } ?? folder
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        do {
            let settings = RenderSettings(project: project, images: MediaLoader.images(for: project, folder: folder),
                                          cursors: MediaLoader.cursors(for: project, folder: folder))
            for (format, resolution) in [(ExportFormat.h264, ExportResolution.p1080), (.gif, .p720)] {
                let built = try await CompositionBuilder.build(project: project, folder: folder, settings: settings,
                                                               shortSide: resolution.shortSide)
                let url = out.appendingPathComponent("demo.\(format.fileExtension)")
                try await Exporter.export(built, format: format, resolution: resolution, to: url) { _ in }
                print("exported \(url.path)")
            }
        } catch {
            print("내보내기 실패: \(error)")
            return 1
        }
        print("project \(folder.path)")
        return 0
    }

    // MARK: - 동작

    private func point(_ p: [Double]) -> CGPoint { CGPoint(x: origin.x + p[0], y: origin.y + p[1]) }

    private func perform(_ a: Storyboard.Action) async {
        if let w = a.wait { try? await Task.sleep(for: .seconds(w)) }
        if let m = a.move { await glide(to: point(m), seconds: a.seconds ?? 0.5, dragging: false) }
        if let c = a.click {
            await glide(to: point(c), seconds: a.seconds ?? 0.4, dragging: false)
            post(.leftMouseDown, at: point(c))
            try? await Task.sleep(for: .milliseconds(70))
            post(.leftMouseUp, at: point(c))
            try? await Task.sleep(for: .milliseconds(150))
        }
        if let d = a.drag, d.count == 2 {
            let from = point(d[0]), to = point(d[1])
            await glide(to: from, seconds: 0.35, dragging: false)
            post(.leftMouseDown, at: from)
            try? await Task.sleep(for: .milliseconds(80))
            await glide(to: to, seconds: a.seconds ?? 0.7, dragging: true)
            post(.leftMouseUp, at: to)
            try? await Task.sleep(for: .milliseconds(150))
        }
        if let k = a.keys { press(k); try? await Task.sleep(for: .milliseconds(250)) }
        if let text = a.type {
            for ch in text {
                typeCharacter(String(ch))
                try? await Task.sleep(for: .milliseconds(45))
            }
        }
    }

    /// 사람처럼 부드럽게 (60Hz, 천천히 시작해 천천히 멈춤)
    private func glide(to target: CGPoint, seconds: Double, dragging: Bool) async {
        let start = cursor
        let frames = max(1, Int(seconds * 60))
        for i in 1...frames {
            let p = Zoom.ease(Double(i) / Double(frames))
            let pt = CGPoint(x: start.x + (target.x - start.x) * p, y: start.y + (target.y - start.y) * p)
            post(dragging ? .leftMouseDragged : .mouseMoved, at: pt)
            try? await Task.sleep(for: .milliseconds(16))
        }
        cursor = target
    }

    private func post(_ type: CGEventType, at p: CGPoint) {
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
        cursor = p
    }

    /// "opt+a", "cmd+shift+r", "return", "esc", "space", "a"
    private func press(_ combo: String) {
        var flags: CGEventFlags = []
        var keyName = ""
        for part in combo.lowercased().split(separator: "+").map(String.init) {
            switch part {
            case "cmd", "command": flags.insert(.maskCommand)
            case "opt", "option", "alt": flags.insert(.maskAlternate)
            case "shift": flags.insert(.maskShift)
            case "ctrl", "control": flags.insert(.maskControl)
            default: keyName = part
            }
        }
        guard let code = KeyMap.code(for: keyName) else { print("모르는 키: \(combo)"); return }
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: down)
            e?.flags = flags
            e?.post(tap: .cghidEventTap)
        }
    }

    private func typeCharacter(_ s: String) {
        let units = Array(s.utf16)
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
            e?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            e?.post(tap: .cghidEventTap)
        }
    }
}

private extension NSEvent {
    /// 지금 마우스 위치 (CG 전역 좌표, y 아래)
    static func mouseLocationCG(screenHeight: CGFloat) -> CGPoint {
        let p = NSEvent.mouseLocation
        return CGPoint(x: p.x, y: screenHeight - p.y)
    }
}

/// 데모 무대: 실제 회사·서비스를 흉내 내지 않는 가상의 화면 (스크린샷·모자이크 시연용)
private struct DemoStage: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.97, green: 0.97, blue: 0.99), Color(red: 0.92, green: 0.94, blue: 0.98)],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("이번 주 배포 현황").font(.system(size: 26, weight: .bold))
                    Spacer()
                    Text("v0.5.0").font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(Color.green.opacity(0.18)))
                }
                HStack(spacing: 14) {
                    card("설치", "1,284", .blue)
                    card("녹화한 영상", "312", .purple)
                    card("평균 편집 시간", "2분 40초", .orange)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("배포 설정").font(.system(size: 15, weight: .semibold))
                    row("채널", "stable")
                    row("서버", "build-01.internal.example")
                    row("API 키", "sk-demo-7f3a-91c2-snapmark-0000")
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(.white))
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("요일별 녹화").font(.system(size: 15, weight: .semibold))
                        HStack(alignment: .bottom, spacing: 18) {
                            ForEach(Array(zip(["월", "화", "수", "목", "금", "토", "일"], [42, 58, 51, 77, 64, 23, 31])), id: \.0) { day, n in
                                VStack(spacing: 6) {
                                    Text("\(n)").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(LinearGradient(colors: [Color(red: 1, green: 0.47, blue: 0.36), Color(red: 0.42, green: 0.27, blue: 0.96)],
                                                             startPoint: .top, endPoint: .bottom))
                                        .frame(width: 34, height: CGFloat(n) * 2.6)
                                    Text(day).font(.system(size: 12)).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(.white))
                    VStack(alignment: .leading, spacing: 10) {
                        Text("최근 녹화").font(.system(size: 15, weight: .semibold))
                        ForEach([("온보딩 튜토리얼", "2:14", "자동 확대 6"), ("버그 재현 #412", "0:48", "모자이크 2"),
                                 ("릴리스 노트 데모", "1:32", "9:16 쇼츠"), ("디자인 리뷰", "3:05", "텍스트 4")], id: \.0) { title, time, tag in
                            HStack {
                                Image(systemName: "play.rectangle.fill").foregroundStyle(Color(red: 0.42, green: 0.27, blue: 0.96))
                                Text(title).font(.system(size: 14))
                                Spacer()
                                Text(tag).font(.system(size: 11, weight: .medium)).padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Capsule().fill(Color.primary.opacity(0.06)))
                                Text(time).font(.system(size: 13, design: .monospaced)).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 6)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(.white))
                }
            }
            .padding(28)
        }
        .foregroundStyle(Color(white: 0.15))
    }

    private func card(_ title: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 28, weight: .bold, design: .rounded)).foregroundStyle(tint)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(.white))
    }

    private func row(_ key: String, _ value: String) -> some View {
        HStack {
            Text(key).font(.system(size: 14)).foregroundStyle(.secondary).frame(width: 70, alignment: .leading)
            Text(value).font(.system(size: 14, design: .monospaced))
        }
    }
}
