import AppKit
import QuartzCore
import SnapmarkCore

/// 녹화하는 동안 커서 위치(초당 60번)와 클릭을 녹화 영역 안 비율로 기록한다.
/// 자동 확대와 "커서 따라가기"에 쓴다. 마우스 전역 감시는 손쉬운 사용 권한이 필요 없다
@MainActor
final class CursorTracker {
    private let target: RecordTarget
    private var timer: Timer?
    private var monitor: Any?
    /// Snapmark 자기 창 클릭은 전역 감시에 안 잡혀서 따로 듣는다
    private var localMonitor: Any?
    private var startTime: CFTimeInterval = 0
    /// 일시정지한 시간 합계와 지금 쉬기 시작한 시각 (녹화 파일에서는 쉰 시간이 빠지므로 기록 시간에서도 뺀다)
    private var pausedTotal: CFTimeInterval = 0
    private var pausedAt: CFTimeInterval?
    private(set) var track = CursorTrack()

    init(target: RecordTarget) { self.target = target }

    func start() {
        startTime = CACurrentMediaTime()
        pausedTotal = 0
        pausedAt = nil
        track = CursorTrack()
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample(click: false) }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            let secondary = event.type == .rightMouseDown
            MainActor.assumeIsolated { self?.sample(click: true, secondary: secondary) }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            // 녹화 막대(멈추기·일시정지), 카메라 미리보기, 메뉴 막대 아이콘을 누른 것은 클릭으로 치지 않는다 (끝에 확대가 생기지 않게)
            let control = event.window.map { $0.level >= .statusBar } ?? true
            let secondary = event.type == .rightMouseDown
            if !control { MainActor.assumeIsolated { self?.sample(click: true, secondary: secondary, own: true) } }
            return event
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        localMonitor = nil
    }

    func pause() {
        if pausedAt == nil { pausedAt = CACurrentMediaTime() }
    }

    func resume() {
        guard let p = pausedAt else { return }
        pausedTotal += CACurrentMediaTime() - p
        pausedAt = nil
    }

    private func sample(click: Bool, secondary: Bool = false, own: Bool = false) {
        guard pausedAt == nil else { return }
        let t = CACurrentMediaTime() - startTime - pausedTotal
        let mouse = NSEvent.mouseLocation
        let p = normalized(mouse)
        guard click else {
            track.samples.append(CursorSample(t: t, x: p.x, y: p.y))
            return
        }
        // 누른 곳이 무엇인지는 단계 가이드 설명에 쓴다. 다른 앱에 묻는 일이라 기다리지 않고 뒤에서 채운다
        track.clicks.append(CursorSample(t: t, x: p.x, y: p.y,
                                         target: ClickTarget(app: own ? "Snapmark" : nil, secondary: secondary ? true : nil)))
        guard !own else { return }
        let global = topLeft(mouse)
        let me = ProcessInfo.processInfo.processIdentifier
        Task.detached(priority: .utility) {
            guard let found = ClickInspector.target(at: global, excluding: me) else { return }
            await MainActor.run { [weak self] in
                guard let self, let i = self.track.clicks.lastIndex(where: { $0.t == t }) else { return }
                var target = self.track.clicks[i].target ?? ClickTarget()
                target.app = found.app ?? target.app
                target.role = found.role
                target.title = found.title
                self.track.clicks[i].target = target
            }
        }
    }

    /// 코코아 화면 좌표 → 전역 좌표 (주 화면 왼쪽 위 원점, y 아래)
    private func topLeft(_ mouse: CGPoint) -> CGPoint {
        let primaryHeight = NSScreen.screens.first { $0.frame.origin == .zero }?.frame.height
            ?? NSScreen.screens.first?.frame.height ?? 0
        return CGPoint(x: mouse.x, y: primaryHeight - mouse.y)
    }

    /// 코코아 화면 좌표(주 화면 왼쪽 아래 원점, y 위) → 녹화 영역 안 비율 (y 아래)
    private func normalized(_ mouse: CGPoint) -> CGPoint {
        let primaryHeight = NSScreen.screens.first { $0.frame.origin == .zero }?.frame.height
            ?? NSScreen.screens.first?.frame.height ?? 0
        let global = CGPoint(x: mouse.x, y: primaryHeight - mouse.y)
        let local = CGPoint(x: global.x - target.displayFrame.minX, y: global.y - target.displayFrame.minY)
        let r = target.rect
        return CGPoint(x: (local.x - r.minX) / max(r.width, 1), y: (local.y - r.minY) / max(r.height, 1))
    }
}

/// 손쉬운 사용으로 화면 한 점의 요소(버튼, 메뉴 항목 등)를 읽는다. 권한이 있을 때만 부른다.
/// 입력한 글자가 남지 않도록 값(value)은 고정 글자(static text)에서만 읽고, 암호 칸은 읽지 않는다
enum ClickInspector {
    struct Found: Sendable {
        var app: String?
        var role: String?
        var title: String?
    }

    /// 앱 이름은 누른 곳 맨 위 창의 주인으로 (누르면서 앱이 바뀌어도 맞다), 요소는 손쉬운 사용 권한이 있을 때만
    static func target(at point: CGPoint, excluding me: pid_t) -> Found? {
        let owner = windowOwner(at: point, excluding: me)
        guard AXIsProcessTrusted() else { return owner.map { Found(app: $0) } }
        guard var found = element(at: point) else { return owner.map { Found(app: $0) } }
        found.app = found.app ?? owner
        return found
    }

    /// 그 점을 덮은 맨 위 창의 앱 이름 (Snapmark 자기 창은 건너뛴다). 창 목록의 주인 이름은 화면 기록 권한 없이도 읽힌다
    static func windowOwner(at point: CGPoint, excluding me: pid_t) -> String? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        for w in list {
            guard (w[kCGWindowOwnerPID as String] as? pid_t) != me,
                  (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.01,
                  let b = w[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: b), rect.contains(point) else { continue }
            // 메뉴 막대는 시스템 창이라, 그 메뉴의 주인인 앞에 있는 앱 이름을 쓴다
            let layer = w[kCGWindowLayer as String] as? Int ?? 0
            if layer == Int(CGWindowLevelForKey(.mainMenuWindow)) || layer == Int(CGWindowLevelForKey(.statusWindow)) {
                return NSWorkspace.shared.frontmostApplication?.localizedName
            }
            return w[kCGWindowOwnerName as String] as? String
        }
        return nil
    }

    private static func element(at point: CGPoint) -> Found? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.3)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success, var element = hit else { return nil }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        let app = NSRunningApplication(processIdentifier: pid)?.localizedName
        // 글자 조각을 누른 경우가 많아서, 이름 있는 요소가 나올 때까지 몇 단계 위로 올라간다
        for _ in 0..<4 {
            let role = string(element, kAXRoleAttribute)
            if role == "AXSecureTextField" { return Found(app: app) }
            var title = string(element, kAXTitleAttribute) ?? string(element, kAXDescriptionAttribute)
            if title == nil, role == "AXStaticText" { title = string(element, kAXValueAttribute) }
            if let title, !title.isEmpty {
                return Found(app: app, role: string(element, kAXRoleDescriptionAttribute), title: title)
            }
            var parent: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &parent) == .success,
                  let p = parent, CFGetTypeID(p) == AXUIElementGetTypeID() else { break }
            element = p as! AXUIElement
        }
        return Found(app: app)
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }
}
