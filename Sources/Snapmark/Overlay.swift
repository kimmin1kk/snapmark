import AppKit
import SnapmarkCore

/// 테두리 없는 전체 화면 패널. 앱을 앞으로 끌어오지 않고도(nonactivating) 키 입력을 받는다.
final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// 캡처 한 번. 디스플레이마다 오버레이를 하나씩 띄우고, 영역을 고른 화면 하나만 활성으로 남긴다.
@MainActor
final class CaptureSession {
    /// pin의 사각형은 고정 창을 띄울 화면 좌표 (찍은 자리 그대로)
    enum Finish { case copy, save, pin(CGRect) }
    /// 스크린샷이면 고른 뒤 그 자리에서 표시, 녹화면 고르자마자 녹화 대상으로 넘긴다
    enum Mode { case screenshot, record }

    let mode: Mode
    private var panels: [OverlayPanel] = []
    private var views: [OverlayView] = []
    private let onEnd: () -> Void
    /// 녹화 모드에서 대상을 고르면 불린다
    var onRecordTarget: ((RecordTarget) -> Void)?

    init(shots: [DisplayShot], windows: [WindowEntry], mode: Mode = .screenshot, onEnd: @escaping () -> Void) {
        self.mode = mode
        self.onEnd = onEnd
        for shot in shots {
            guard let screen = NSScreen.screens.first(where: { $0.displayID == shot.displayID }) else { continue }
            let panel = OverlayPanel(
                contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered, defer: false
            )
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            panel.isOpaque = true
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.isReleasedWhenClosed = false
            panel.acceptsMouseMovedEvents = true
            panel.setFrame(screen.frame, display: false)

            // 디스플레이 로컬로 옮기고, 이 화면에 걸친 창만 남긴다 (테두리는 자르지 않음)
            let screenRect = CGRect(origin: .zero, size: shot.frame.size)
            let local = windows
                .map { WindowEntry(id: $0.id, frame: Geometry.displayLocal($0.frame, displayOrigin: shot.frame.origin)) }
                .filter { $0.frame.intersects(screenRect) }
            let view = OverlayView(frame: CGRect(origin: .zero, size: screen.frame.size), shot: shot, windowRects: local)
            view.session = self
            panel.contentView = view
            panels.append(panel)
            views.append(view)
        }
    }

    var isEmpty: Bool { panels.isEmpty }

    func show() {
        NSApp.activate()
        let mouse = NSEvent.mouseLocation
        for (panel, view) in zip(panels, views) {
            panel.orderFrontRegardless()
            view.updateHover(at: view.convert(panel.convertPoint(fromScreen: mouse), from: nil))
        }
        // 마우스가 있는 화면이 키 입력을 받는다
        let index = panels.firstIndex { $0.frame.contains(mouse) } ?? 0
        if panels.indices.contains(index) {
            panels[index].makeKey()
            panels[index].makeFirstResponder(views[index])
        }
    }

    /// 마우스가 다른 화면으로 넘어가면 그 화면만 창 강조를 보인다
    func hoverMoved(to view: OverlayView) {
        for other in views where other !== view { other.clearHover() }
        if let panel = view.window, !panel.isKeyWindow {
            panel.makeKey()
            panel.makeFirstResponder(view)
        }
    }

    /// 한 화면에서 영역을 고르기 시작하면 나머지 화면은 어둡게 잠근다
    func claim(_ view: OverlayView) {
        for other in views where other !== view { other.isActive = false }
        view.isActive = true
    }

    func cancel() { close() }

    /// 스크롤 캡처: 오버레이를 닫고 고른 영역에 테두리만 남겨 스크롤하는 동안 이어 찍는다
    func startScrollCapture(rect: CGRect, shot: DisplayShot) {
        close()
        ScrollCapture.start(displayID: shot.displayID, displayFrame: shot.frame, rect: rect)
    }

    /// 녹화 모드: 고른 영역(창이면 그 창)을 녹화 대상으로 넘기고 오버레이를 닫는다
    func chooseRecordTarget(rect: CGRect, windowID: CGWindowID?, shot: DisplayShot) {
        let target = RecordTarget(displayID: shot.displayID, displayFrame: shot.frame, rect: rect, windowID: windowID)
        let callback = onRecordTarget
        close()
        callback?(target)
    }

    func complete(_ image: CGImage, scale: CGFloat, how: Finish) {
        close()
        History.record(image, scale: scale)
        switch how {
        case .copy:
            Output.copy(image, scale: scale)
        case .pin(let frame):
            Pins.show(image, scale: scale, at: frame)
        case .save:
            do {
                try Output.save(image, scale: scale)
            } catch {
                Output.copy(image, scale: scale)
                let alert = NSAlert(error: error)
                alert.informativeText = L("저장하지 못해서 클립보드에 대신 복사했습니다.\n\(error.localizedDescription)", "Couldn't save, so it was copied to the clipboard instead.\n\(error.localizedDescription)")
                alert.runModal()
            }
        }
    }

    private func close() {
        // 색상 패널이 떠 있으면 같이 닫는다 (오버레이보다 위 레벨이라 혼자 남으면 화면을 가린다)
        let colorPanel = NSColorPanel.shared
        if colorPanel.isVisible { colorPanel.orderOut(nil) }
        colorPanel.setTarget(nil)
        colorPanel.setAction(nil)
        if NSFontPanel.shared.isVisible { NSFontPanel.shared.orderOut(nil) }
        NSFontManager.shared.target = nil
        for panel in panels { panel.orderOut(nil) }
        panels.removeAll()
        views.removeAll()
        onEnd()
    }
}
