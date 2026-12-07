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
        /// 이 단계를 몇 배속으로 보여 줄지 (기다리는 구간을 빨리 넘길 때)
        var speed: Double?
        var actions: [Action]
    }

    struct Action: Decodable {
        var move: [Double]?
        var click: [Double]?
        var drag: [[Double]]?
        var keys: String?
        var type: String?
        /// 클립보드에 넣고 ⌘A, ⌘V로 입력 칸 내용을 바꾼다 (한글 입력기와 상관없이 정확히 들어간다)
        var paste: String?
        /// 앱을 열거나 앞으로 가져온다 (번들 ID 또는 .app 경로)
        var open: String?
        /// 입력 칸에서 포커스를 뺀다 (뒤이은 단축키가 입력 칸에 들어가지 않게)
        var resign: Bool?
        var wait: Double?
        var seconds: Double?
        /// 커서 아래 창을 이만큼(포인트, 양수 = 아래로) 마우스 휠로 부드럽게 스크롤한다. 키 입력과 달리 앞에 있는 앱과 상관없다
        var scroll: Double?
    }

    var stage: Bool?
    /// true면 녹화하지 않고 무대만 dryRunSeconds초 띄운다 (좌표를 정하려고 화면을 찍을 때)
    var dryRun: Bool?
    var dryRunSeconds: Double?
    /// false면 녹화 없이 동작만 한다 (로그인처럼 영상에 남기면 안 되는 준비 단계)
    var record: Bool?
    /// false면 녹화 폴더(project.json)만 남기고 demo.mp4·gif는 만들지 않는다 (나중에 여러 녹화를 엮을 때)
    var export: Bool?
    var coords: String?
    var region: [Double]?
    var aspect: AspectRatio?
    var look: String?
    var outro: String?
    var output: String?
    /// 촬영하는 동안만 쓸 앱 언어 ("ko", "en"). 끝나면 원래대로
    var language: String?
    /// 자막 서체 PostScript 이름 (없으면 시스템 서체)
    var captionFont: String?
    /// Snapmark 말고도 키를 보내도 되는 앱의 번들 ID (예: "com.apple.TextEdit"). 여기 없는 앱이 앞에 있으면 키를 보내지 않는다
    var allowKeysTo: [String]?
    var steps: [Step]
}

@available(macOS 26.0, *)
@MainActor
final class StoryboardRunner {
    /// 콘티를 돌리는 중이면 true. 이때는 영상 속 ⌥⇧R 녹화도 Snapmark 창을 포함한다 (빼면 무대 뒤 화면이 찍힌다)
    static var isRunning = false

    private let board: Storyboard
    private let boardURL: URL
    private var stageWindow: NSWindow?
    private var origin = CGPoint.zero
    private var cursor = CGPoint.zero
    /// open으로 마지막에 앞으로 올린 앱 (키 입력 대상)
    private var lastOpened: NSRunningApplication?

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
            window.title = "Snapmark Demo"
            window.contentView = NSHostingView(rootView: DemoStage())
            window.isReleasedWhenClosed = false
            window.setFrame(frame, display: true)
            // 터미널에서 실행하면 macOS가 앱을 앞으로 못 나오게 해서 무대가 다른 창 뒤에 숨는다. 떠 있는 창으로 띄운다
            window.level = .floating
            window.collectionBehavior = [.moveToActiveSpace]
            NSApp.activate()
            window.orderFrontRegardless()
            window.makeKey()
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
        // 데모가 클립보드를 쓰므로(스크린샷 복사, 자막 붙여넣기) 끝나면 원래 내용으로 돌려놓는다
        let savedClipboard = NSPasteboard.general.pasteboardItems?.map { item -> NSPasteboardItem in
            let copy = NSPasteboardItem()
            for type in item.types { if let data = item.data(forType: type) { copy.setData(data, forType: type) } }
            return copy
        } ?? []
        defer {
            NSPasteboard.general.clearContents()
            if !savedClipboard.isEmpty { NSPasteboard.general.writeObjects(savedClipboard) }
        }
        // 클립보드를 되돌린 뒤에 끝나도록 defer 다음에 둔다 (붙여 넣은 비밀번호가 남지 않게)
        if board.record == false {
            for step in board.steps { for action in step.actions { await perform(action) } }
            print("done (not recorded)")
            return 0
        }
        // 영상 속 녹화가 마이크 권한을 묻지 않게 잠시 끈다 (끝나면 되돌린다)
        let micKey = "recordMicrophone"
        let savedMic = UserDefaults.standard.object(forKey: micKey)
        UserDefaults.standard.set(false, forKey: micKey)
        // 촬영 동안 앱 언어와 텍스트 서체를 콘티에 맞춘다 (끝나면 되돌린다)
        let savedLanguage = AppLanguage.setting
        if let raw = board.language, let lang = AppLanguage(rawValue: raw) { AppLanguage.setting = lang }
        let savedFont = FontMemory.last
        FontMemory.last = nil
        Self.isRunning = true
        defer {
            AppLanguage.setting = savedLanguage
            FontMemory.last = savedFont
            Self.isRunning = false
            if let savedMic { UserDefaults.standard.set(savedMic, forKey: micKey) } else { UserDefaults.standard.removeObject(forKey: micKey) }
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
        // 지켜보는 사람이 없으니 화면이 잠겼다 풀리면 저절로 이어 간다
        recorder.resumesAfterUnlock = true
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
                        && (w.frame != stageFrame || w.level != .floating) {
                        w.setFrame(stageFrame, display: true)
                        w.level = .floating   // 무대처럼 다른 앱 창 위에
                        w.orderFrontRegardless()
                        w.makeKey()
                    }
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        defer { keeper.cancel() }

        // 단계 실행
        var captions: [(String, Double, Double)] = []
        var zooms: [(Double, Double, Double)] = []
        var paced: [(Double, Double, Double)] = []
        for step in board.steps {
            let start = recorder.clock.elapsed()
            for action in step.actions { await perform(action) }
            try? await Task.sleep(for: .seconds(0.6))
            let end = recorder.clock.elapsed()
            if let c = step.caption { captions.append((c, start, end)) }
            if let z = step.zoom { zooms.append((z, start, end)) }
            if let sp = step.speed, abs(sp - 1) > 0.01 { paced.append((start, end, sp)) }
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
        // 단계별 배속: 녹화를 단계 경계에서 나눠 그 구간만 빠르게
        let duration = project.asset(VideoProject.recordingAssetID)?.duration ?? total
        var clips: [Clip] = []
        var cursorTime = 0.0
        for (s, e, sp) in paced {
            let s = min(max(s, cursorTime), duration), e = min(e, duration)
            if s - cursorTime > 0.05 { clips.append(Clip(start: cursorTime, end: s)) }
            if e - s > 0.05 { clips.append(Clip(start: s, end: e, speed: sp)) }
            cursorTime = max(cursorTime, e)
        }
        if duration - cursorTime > 0.05 { clips.append(Clip(start: cursorTime, end: duration)) }
        if !clips.isEmpty { project.clips = clips }
        // 자막은 배속을 반영한 출력 시간에 (최소 1.2초)
        project.texts = captions.map { c in
            let a = project.outputTimeClamped(atSource: c.1), b = project.outputTimeClamped(atSource: c.2)
            return TextOverlay(text: c.0, at: a, duration: max(b - a, 1.2), fontName: board.captionFont, size: 0.05,
                               position: CGPoint(x: 0.5, y: 0.9))
        }
        if let outro = board.outro {
            let end = project.videoDuration
            project.texts.append(TextOverlay(text: outro, at: max(0, end - 2.0), duration: 2.0, fontName: board.captionFont,
                                             size: 0.075, position: CGPoint(x: 0.5, y: 0.5)))
        }
        RecordingStore.save(project, to: RecordingStore.projectURL(in: folder))
        if board.export == false {
            print("project \(folder.path)")
            return 0
        }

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
        if let target = a.open { await openApp(target) }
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
        if let amount = a.scroll {
            // seconds 동안 60분의 1초마다 나눠 보낸다
            let n = max(1, Int(((a.seconds ?? 0.6) * 60).rounded()))
            var sent = 0.0
            for i in 1...n {
                let target = amount * Double(i) / Double(n)
                let delta = Int32((target - sent).rounded())
                sent += Double(delta)
                if delta != 0, let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -delta, wheel2: 0, wheel3: 0) {
                    e.location = cursor
                    e.post(tap: .cghidEventTap)
                }
                try? await Task.sleep(for: .milliseconds(16))
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
        if let k = a.keys {
            await refocusForKeys()
            if Self.isGlobalShortcut(k) || canType() {
                press(Self.isGlobalShortcut(k) ? Self.resolvedCombo(k) : k)
            } else {
                print("건너뜀: Snapmark가 앞에 없어서 키 \(k)를 보내지 않음 (다른 앱에 입력되지 않게)")
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
        if let text = a.paste {
            await refocusForKeys()
            guard canType() else {
                print("건너뜀: Snapmark가 앞에 없어서 붙여 넣지 않음")
                return
            }
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(text, forType: .string)
            // 클립보드 기록 앱이 남기지 않게 (비밀번호를 붙여 넣을 때도 쓴다)
            pb.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
            pb.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
            press("cmd+a"); try? await Task.sleep(for: .milliseconds(150))
            press("cmd+v"); try? await Task.sleep(for: .milliseconds(250))
        }
        if a.resign == true {
            NSApp.keyWindow?.makeFirstResponder(nil)
            try? await Task.sleep(for: .milliseconds(150))
        }
        if let text = a.type {
            await refocusForKeys()
            guard canType() else {
                print("건너뜀: Snapmark가 앞에 없어서 글자를 보내지 않음")
                return
            }
            for ch in text {
                typeCharacter(String(ch))
                try? await Task.sleep(for: .milliseconds(45))
            }
        }
    }

    /// Snapmark의 전역 단축키는 어느 앱이 앞에 있어도 Snapmark로 간다
    private static func isGlobalShortcut(_ combo: String) -> Bool {
        ShortcutAction.allCases.contains { normalized($0.defaultShortcut.storyboardName) == normalized(combo)
            || normalized(ShortcutStore.shortcut(for: $0).storyboardName) == normalized(combo) }
    }

    /// 콘티의 기본 조합(opt+a 등)은 "그 동작"으로 본다: 사용자가 단축키를 바꿨으면 지금 설정된 조합을 누른다
    private static func resolvedCombo(_ combo: String) -> String {
        guard let action = ShortcutAction.allCases.first(where: { normalized($0.defaultShortcut.storyboardName) == normalized(combo) })
        else { return combo }
        return ShortcutStore.shortcut(for: action).storyboardName
    }

    /// 보조키 순서를 무시하고 비교하려고 정렬한다
    private static func normalized(_ combo: String) -> String {
        combo.lowercased().split(separator: "+").map(String.init).sorted().joined(separator: "+")
    }

    /// 일반 키를 보내도 되는지: Snapmark가 활성 앱이거나 Snapmark 창(스크린샷 오버레이 포함)이 키 입력을 받는 중
    /// 마지막으로 연 앱이 키를 받아도 되는 앱인데 다른 앱(녹화 막대 등)에 밀려 있으면 다시 앞으로 올린다.
    /// 다른 앱은 건드리지 않는다: 사용자가 직접 다른 앱으로 옮겼다면 그 앱이 allowKeysTo에 없으니 키는 여전히 보내지 않는다
    private func refocusForKeys() async {
        guard let app = lastOpened, !app.isTerminated,
              let id = app.bundleIdentifier, board.allowKeysTo?.contains(id) == true,
              NSWorkspace.shared.frontmostApplication?.processIdentifier != app.processIdentifier,
              NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Bundle.main.bundleIdentifier
        else { return }
        bringToFront(app)
        try? await Task.sleep(for: .milliseconds(200))
    }

    private func canType() -> Bool {
        if NSApp.isActive || NSApp.keyWindow != nil { return true }
        guard let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else { return false }
        return board.allowKeysTo?.contains(front) ?? false
    }

    /// 번들 ID나 .app 경로로 앱을 열고 앞으로 가져온다
    private func openApp(_ target: String) async {
        let url: URL? = target.hasSuffix(".app")
            ? URL(fileURLWithPath: (target as NSString).expandingTildeInPath)
            : NSWorkspace.shared.urlForApplication(withBundleIdentifier: target)
        guard let url else { print("app not found: \(target)"); return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        let app = try? await NSWorkspace.shared.openApplication(at: url, configuration: config)
        try? await Task.sleep(for: .seconds(0.6))
        // macOS 14부터는 뒤에 있는 앱이 다른 앱을 앞으로 데려올 수 없어서(협력형 활성화) activates가 무시될 수 있다.
        // 손쉬운 사용 API로 그 앱을 맨 앞으로 올린다 (콘티 실행기는 이미 손쉬운 사용 권한이 있다)
        if let app, NSWorkspace.shared.frontmostApplication?.processIdentifier != app.processIdentifier {
            bringToFront(app)
        }
        try? await Task.sleep(for: .seconds(0.4))
    }

    /// 앱을 맨 앞으로 올린다 (키 입력이 그 앱으로 가게)
    private func bringToFront(_ app: NSRunningApplication) {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetAttributeValue(element, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        lastOpened = app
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
        let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left)
        // 앞서 누른 단축키의 ⌥⇧ 상태가 묻지 않게 비운다 (Shift가 남으면 영역 드래그가 정사각형이 된다)
        e?.flags = []
        e?.post(tap: .cghidEventTap)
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
                    Text("Release overview").font(.system(size: 26, weight: .bold))
                    Spacer()
                    Text("v0.21.0").font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(Color.green.opacity(0.18)))
                }
                HStack(spacing: 14) {
                    card("Installs", "1,284", .blue)
                    card("Videos recorded", "312", .purple)
                    card("Avg. edit time", "2m 40s", .orange)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Deploy settings").font(.system(size: 15, weight: .semibold))
                    row("Channel", "stable")
                    row("Server", "build-01.internal.example")
                    row("API key", "sk-demo-7f3a-91c2-snapmark-0000")
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(.white))
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Recordings by day").font(.system(size: 15, weight: .semibold))
                        HStack(alignment: .bottom, spacing: 18) {
                            ForEach(Array(zip(["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"], [42, 58, 51, 77, 64, 23, 31])), id: \.0) { day, n in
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
                        Text("Recent recordings").font(.system(size: 15, weight: .semibold))
                        ForEach([("Onboarding tutorial", "2:14", "6 auto zooms"), ("Bug repro #412", "0:48", "2 mosaics"),
                                 ("Release notes demo", "1:32", "9:16 Shorts"), ("Design review", "3:05", "4 captions")], id: \.0) { title, time, tag in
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
            Text(key).font(.system(size: 14)).foregroundStyle(.secondary).frame(width: 80, alignment: .leading)
            Text(value).font(.system(size: 14, design: .monospaced))
        }
    }
}
