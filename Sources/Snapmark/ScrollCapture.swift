import AppKit
import ScreenCaptureKit
import SnapmarkCore
import SwiftUI

/// 스크롤 캡처: 고른 영역에 테두리만 남기고, 그 안을 스크롤하는 동안 계속 찍어 한 장으로 이어 붙인다.
/// ↩ 복사, ⌘S 저장, Esc 취소. 자동 스크롤은 손쉬운 사용 권한이 있을 때 영역 안에 스크롤을 보낸다
@MainActor
final class ScrollCapture {
    private static var current: ScrollCapture?
    static var isRunning: Bool { current != nil }

    /// rect는 디스플레이 로컬 포인트(왼쪽 위 원점), displayFrame은 전역 CG 좌표
    static func start(displayID: CGDirectDisplayID, displayFrame: CGRect, rect: CGRect) {
        guard current == nil else { return }
        let c = ScrollCapture(displayID: displayID, displayFrame: displayFrame, rect: rect.integral)
        current = c
        c.begin()
    }

    private let displayID: CGDirectDisplayID
    private let rect: CGRect
    /// 전역 CG 좌표의 영역 (자동 스크롤 위치)
    private let globalRect: CGRect
    private let state = ScrollCaptureState()
    private let worker = StitchWorker()
    private var framePanel: NSPanel?
    private var controlPanel: NSPanel?
    private var loop: Task<Void, Never>?
    private var scale: CGFloat = 2
    private var stillCount = 0

    private init(displayID: CGDirectDisplayID, displayFrame: CGRect, rect: CGRect) {
        self.displayID = displayID
        self.rect = rect
        self.globalRect = rect.offsetBy(dx: displayFrame.minX, dy: displayFrame.minY)
    }

    /// 전역 CG 좌표(왼쪽 위 원점) → AppKit 화면 좌표(왼쪽 아래 원점)
    private func appKitRect(_ r: CGRect) -> CGRect {
        let primary = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: r.minX, y: primary - r.maxY, width: r.width, height: r.height)
    }

    private func begin() {
        showFrame()
        showControls()
        loop = Task { [weak self] in await self?.run() }
    }

    private func showFrame() {
        let outer = appKitRect(globalRect).insetBy(dx: -4, dy: -4)
        let panel = NSPanel(contentRect: outer, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = FrameView(frame: CGRect(origin: .zero, size: outer.size))
        panel.orderFrontRegardless()
        framePanel = panel
    }

    private func showControls() {
        let size = CGSize(width: 420, height: 64)
        let area = appKitRect(globalRect)
        let screen = NSScreen.screens.first { $0.frame.intersects(area) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? area
        var origin = CGPoint(x: area.midX - size.width / 2, y: area.minY - size.height - 12)
        if origin.y < visible.minY { origin.y = area.maxY + 12 }
        if origin.y + size.height > visible.maxY { origin.y = area.minY + 12 }
        origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)

        let panel = ControlPanel(contentRect: CGRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: ScrollControls(state: state, actions: .init(
            copy: { [weak self] in self?.finish(save: false) },
            save: { [weak self] in self?.finish(save: true) },
            cancel: { [weak self] in self?.end() },
            toggleAuto: { [weak self] in self?.toggleAuto() })))
        panel.orderFrontRegardless()
        panel.makeKey()
        controlPanel = panel
    }

    private func run() async {
        // 내 창(테두리·조작 막대)은 빼고 찍는다
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let display = content.displays.first(where: { $0.displayID == displayID }) else {
            state.message = L("화면을 찾지 못했습니다", "Couldn't find the display")
            return
        }
        let mine = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: mine, exceptingWindows: [])
        scale = CGFloat(filter.pointPixelScale)
        let config = SCStreamConfiguration()
        config.sourceRect = rect
        config.width = Int((rect.width * scale).rounded())
        config.height = Int((rect.height * scale).rounded())
        config.showsCursor = false

        while !Task.isCancelled {
            if let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) {
                let result = await worker.add(image)
                update(result)
            }
            try? await Task.sleep(for: .milliseconds(state.auto ? 220 : 120))
            if state.auto { scrollOnce() }
        }
    }

    private func update(_ result: ScrollStitcher.Result) {
        switch result {
        case .started:
            state.message = L("영역 안을 천천히 아래로 스크롤하세요", "Scroll down slowly inside the frame")
        case .appended:
            stillCount = 0
            state.message = L("이어 붙이는 중…", "Stitching…")
        case .unchanged:
            stillCount += 1
            // 자동 스크롤인데 더 내려가지 않으면 끝에 닿은 것
            if state.auto, stillCount >= 4 {
                state.auto = false
                state.message = L("끝까지 내려왔습니다. ↩ 복사, ⌘S 저장", "Reached the end. ↩ to copy, ⌘S to save")
            }
        case .lost:
            state.message = L("너무 빨리 넘어갔습니다. 조금 위로 올렸다가 천천히 내려 주세요", "Scrolled too fast. Scroll back up a little and go slower")
        case .full:
            state.auto = false
            state.message = L("최대 길이에 닿았습니다. ↩ 복사, ⌘S 저장", "Reached the maximum length. ↩ to copy, ⌘S to save")
        }
        Task { [weak self] in
            guard let self else { return }
            let h = await self.worker.height
            self.state.height = Int(CGFloat(h) / self.scale)
        }
    }

    private func toggleAuto() {
        if state.auto { state.auto = false; return }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        guard AXIsProcessTrustedWithOptions(options) else {
            state.message = L("자동 스크롤은 손쉬운 사용 권한이 필요합니다. 켠 뒤 다시 눌러 주세요", "Auto scroll needs Accessibility permission. Turn it on, then try again")
            return
        }
        stillCount = 0
        // 스크롤은 커서 아래 창으로 가므로 커서를 영역 가운데로 옮긴다
        CGWarpMouseCursorPosition(CGPoint(x: globalRect.midX, y: globalRect.midY))
        state.auto = true
    }

    /// 영역 높이의 40%만큼 아래로 (겹치는 부분이 충분히 남게)
    private func scrollOnce() {
        let amount = Int32(-(rect.height * 0.4))
        guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: amount, wheel2: 0, wheel3: 0) else { return }
        event.location = CGPoint(x: globalRect.midX, y: globalRect.midY)
        event.post(tap: .cghidEventTap)
    }

    private func finish(save: Bool) {
        loop?.cancel()
        let scale = scale
        Task { [weak self] in
            guard let self else { return }
            guard let image = await self.worker.compose() else { self.end(); return }
            self.end()
            History.record(image, scale: scale)
            if save {
                do {
                    let url = try Output.save(image, scale: scale)
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                } catch {
                    Output.copy(image, scale: scale)
                    NSAlert(error: error).runModal()
                }
            } else {
                Output.copy(image, scale: scale)
            }
        }
    }

    private func end() {
        loop?.cancel()
        state.auto = false
        framePanel?.orderOut(nil)
        controlPanel?.orderOut(nil)
        framePanel = nil
        controlPanel = nil
        Self.current = nil
    }
}

/// 이어 붙이기는 무거워서 메인 스레드 밖에서 한다
private actor StitchWorker {
    private var stitcher = ScrollStitcher()
    var height: Int { stitcher.height }
    func add(_ image: CGImage) -> ScrollStitcher.Result { stitcher.add(image) }
    func compose() -> CGImage? { stitcher.compose() }
}

@MainActor @Observable
private final class ScrollCaptureState {
    var message = L("영역 안을 천천히 아래로 스크롤하세요", "Scroll down slowly inside the frame")
    var height = 0
    var auto = false
}

/// 조작 막대 (키 입력을 받아야 해서 키 창이 될 수 있게 한다)
private final class ControlPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private struct ScrollControls: View {
    struct Actions {
        let copy: () -> Void
        let save: () -> Void
        let cancel: () -> Void
        let toggleAuto: () -> Void
    }

    let state: ScrollCaptureState
    let actions: Actions

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("스크롤 캡처", "Scrolling capture") + (state.height > 0 ? "  ·  \(state.height)pt" : ""))
                    .font(.system(size: 12, weight: .semibold))
                Text(state.message).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 4)
            Button(state.auto ? L("멈춤", "Stop") : L("자동", "Auto"), action: actions.toggleAuto)
                .help(L("영역 안을 자동으로 스크롤합니다 (손쉬운 사용 권한 필요)", "Scrolls inside the frame for you (needs Accessibility permission)"))
            Button(L("저장", "Save"), action: actions.save).keyboardShortcut("s", modifiers: .command)
            Button(L("복사", "Copy"), action: actions.copy).keyboardShortcut(.defaultAction)
            Button(action: actions.cancel) { Image(systemName: "xmark") }
                .keyboardShortcut(.cancelAction)
                .help(L("취소  Esc", "Cancel  Esc"))
        }
        .controlSize(.small)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// 영역 둘레의 점선 테두리 (영역 바깥에 그려 찍히지 않게 한다)
private final class FrameView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 1.5, dy: 1.5)
        let path = NSBezierPath(rect: r)
        path.lineWidth = 3
        path.setLineDash([8, 5], count: 2, phase: 0)
        NSColor.systemRed.setStroke()
        path.stroke()
    }
}
