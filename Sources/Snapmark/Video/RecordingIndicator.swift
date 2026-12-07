import AVFoundation
import AppKit
import SwiftUI

/// 녹화 중 표시: 녹화 영역 둘레의 빨간 테두리, 타이머·멈추기·취소 막대, 시작 전 카운트다운.
/// Snapmark 창은 녹화에서 빠지므로(ScreenRecorder) 이 표시들은 영상에 찍히지 않는다
@MainActor
final class RecordingIndicator {
    private var border: NSPanel?
    private var controls: NSPanel?
    private var countdownPanel: NSPanel?
    private var cameraPanel: NSPanel?
    private let screenRect: CGRect
    private let screenFrame: CGRect

    var onStop: (() -> Void)?
    var onCancel: (() -> Void)?
    var onTogglePause: (() -> Void)?

    /// target: 녹화 대상 (디스플레이 로컬 좌표) → 코코아 화면 좌표로 바꿔 둔다
    init(target: RecordTarget) {
        let primaryHeight = NSScreen.screens.first { $0.frame.origin == .zero }?.frame.height ?? NSScreen.main?.frame.height ?? 0
        let global = target.rect.offsetBy(dx: target.displayFrame.minX, dy: target.displayFrame.minY)
        let rect = CGRect(x: global.minX, y: primaryHeight - global.maxY, width: global.width, height: global.height)
        screenRect = rect
        screenFrame = NSScreen.screens.first { $0.frame.intersects(rect) }?.frame ?? NSScreen.main?.frame ?? rect
    }

    /// 녹화 영역 가운데에 3, 2, 1을 띄운다. Esc나 취소를 누르면 false
    func countdown(from seconds: Int = 3) async -> Bool {
        let size = CGSize(width: 150, height: 150)
        let panel = makePanel(CGRect(x: screenRect.midX - size.width / 2, y: screenRect.midY - size.height / 2,
                                     width: size.width, height: size.height), clickThrough: true)
        countdownPanel = panel
        showBorder()
        for n in stride(from: seconds, to: 0, by: -1) {
            panel.contentView = NSHostingView(rootView: CountdownView(number: n))
            panel.orderFrontRegardless()
            try? await Task.sleep(for: .seconds(1))
            if countdownPanel == nil { return false } // 그사이 취소됨
        }
        panel.orderOut(nil)
        countdownPanel = nil
        return true
    }

    func showRecording(clock: RecordingClock) {
        showBorder()
        let size = CGSize(width: 290, height: 40)
        // 영역 아래쪽 바깥, 자리가 없으면 위쪽 바깥, 그것도 없으면 영역 안 아래쪽
        var origin = CGPoint(x: screenRect.midX - size.width / 2, y: screenRect.minY - size.height - 10)
        if origin.y < screenFrame.minY + 4 { origin.y = screenRect.maxY + 10 }
        if origin.y + size.height > screenFrame.maxY - 30 { origin.y = screenRect.minY + 24 }
        origin.x = min(max(origin.x, screenFrame.minX + 6), screenFrame.maxX - size.width - 6)
        let panel = makePanel(CGRect(origin: origin, size: size), clickThrough: false)
        panel.contentView = NSHostingView(rootView: RecordingControls(
            clock: clock,
            onStop: { [weak self] in self?.onStop?() },
            onCancel: { [weak self] in self?.onCancel?() },
            onTogglePause: { [weak self] in self?.onTogglePause?() }
        ))
        panel.orderFrontRegardless()
        controls = panel
    }

    /// 카메라를 찍는 동안 내 얼굴을 녹화 영역 오른쪽 아래에 작은 원으로 보여 준다 (끌어 옮길 수 있고, 영상에는 안 찍힌다.
    /// 영상 속 카메라 창의 자리·크기는 편집기에서 정한다)
    func showCamera(_ session: AVCaptureSession) {
        let d: CGFloat = 150
        var origin = CGPoint(x: screenRect.maxX - d - 24, y: screenRect.minY + 80)
        origin.x = min(max(origin.x, screenFrame.minX + 6), screenFrame.maxX - d - 6)
        let panel = makePanel(CGRect(origin: origin, size: CGSize(width: d, height: d)), clickThrough: false)
        panel.isMovableByWindowBackground = true
        let view = NSView(frame: CGRect(x: 0, y: 0, width: d, height: d))
        view.wantsLayer = true
        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        preview.cornerRadius = d / 2
        preview.masksToBounds = true
        preview.borderWidth = 3
        preview.borderColor = NSColor.white.withAlphaComponent(0.9).cgColor
        if let c = preview.connection, c.isVideoMirroringSupported {
            c.automaticallyAdjustsVideoMirroring = false
            c.isVideoMirrored = true
        }
        view.layer?.addSublayer(preview)
        panel.contentView = view
        panel.orderFrontRegardless()
        cameraPanel = panel
    }

    /// 일시정지 상태에 맞춰 테두리 색을 바꾼다 (빨강 = 녹화 중, 노랑 = 일시정지)
    func setPaused(_ paused: Bool) {
        border?.contentView = paused ? NSHostingView(rootView: PausedBorderView()) : NSHostingView(rootView: BorderView())
    }

    func close() {
        for p in [border, controls, countdownPanel, cameraPanel] { p?.orderOut(nil) }
        border = nil; controls = nil; countdownPanel = nil; cameraPanel = nil
    }

    private func showBorder() {
        guard border == nil else { return }
        let frame = screenRect.insetBy(dx: -4, dy: -4).intersection(screenFrame)
        let panel = makePanel(frame, clickThrough: true)
        panel.contentView = NSHostingView(rootView: BorderView())
        panel.orderFrontRegardless()
        border = panel
    }

    private func makePanel(_ frame: CGRect, clickThrough: Bool) -> NSPanel {
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = clickThrough
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        return panel
    }
}

private struct BorderView: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .strokeBorder(Color.red.opacity(0.9), style: StrokeStyle(lineWidth: 3, dash: [10, 5]))
    }
}

/// 일시정지 중에는 테두리를 노랗게
private struct PausedBorderView: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .strokeBorder(Color.yellow.opacity(0.95), style: StrokeStyle(lineWidth: 3, dash: [10, 5]))
    }
}

private struct CountdownView: View {
    let number: Int
    var body: some View {
        ZStack {
            Circle().fill(.black.opacity(0.6))
            Text("\(number)").font(.system(size: 80, weight: .bold, design: .rounded)).foregroundStyle(.white)
        }
    }
}

/// 녹화 중 막대: ● 0:12 | ⏸ | ■ 멈추기 | 휴지통(버리기). 일시정지 중이면 타이머가 멈추고 "일시정지됨"
private struct RecordingControls: View {
    let clock: RecordingClock
    let onStop: () -> Void
    let onCancel: () -> Void
    let onTogglePause: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            SwiftUI.TimelineView(.periodic(from: clock.start, by: 0.5)) { context in
                let s = Int(clock.elapsed(at: context.date))
                let blink = Int(context.date.timeIntervalSince(clock.start) * 2) % 2 == 0
                HStack(spacing: 6) {
                    if clock.isPaused {
                        Image(systemName: "pause.fill").font(.caption).foregroundStyle(.yellow).opacity(blink ? 1 : 0.4)
                    } else {
                        Circle().fill(Color.red).frame(width: 9, height: 9).opacity(blink ? 1 : 0.35)
                    }
                    Text(String(format: "%d:%02d", s / 60, s % 60)).font(.system(.body, design: .monospaced)).foregroundStyle(.white)
                    if clock.isPaused { Text(L("일시정지됨", "Paused")).font(.caption).foregroundStyle(.yellow) }
                }
            }
            Spacer(minLength: 0)
            Button(action: onTogglePause) {
                Image(systemName: clock.isPaused ? "play.fill" : "pause.fill").foregroundStyle(.white)
            }
            .buttonStyle(.borderless)
            .help((clock.isPaused ? L("이어서 녹화", "Resume") : L("일시정지", "Pause")) + "  " + ShortcutStore.display(.pause))
            Button(action: onStop) {
                Label(L("멈추기", "Stop"), systemImage: "stop.fill").font(.callout.bold())
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .controlSize(.small)
            .help(L("녹화 멈추고 편집기 열기", "Stop and open the editor") + "  " + ShortcutStore.display(.record))
            Button(action: onCancel) { Image(systemName: "trash").foregroundStyle(.white.opacity(0.85)) }
                .buttonStyle(.borderless)
                .help(L("녹화 버리기", "Discard recording"))
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Capsule().fill(Color.black.opacity(0.78)))
    }
}
