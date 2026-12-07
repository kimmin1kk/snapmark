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
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample(click: true) }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            // 녹화 막대(멈추기·일시정지), 카메라 미리보기, 메뉴 막대 아이콘을 누른 것은 클릭으로 치지 않는다 (끝에 확대가 생기지 않게)
            let control = event.window.map { $0.level >= .statusBar } ?? true
            if !control { MainActor.assumeIsolated { self?.sample(click: true) } }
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

    private func sample(click: Bool) {
        guard pausedAt == nil else { return }
        let t = CACurrentMediaTime() - startTime - pausedTotal
        let p = normalized(NSEvent.mouseLocation)
        let s = CursorSample(t: t, x: p.x, y: p.y)
        if click { track.clicks.append(s) } else { track.samples.append(s) }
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
