import AppKit
import Carbon.HIToolbox
import SwiftUI

/// 녹화 폴더 하나를 여는 편집기 창. 단축키는 물리 키 위치로 읽어서 한글 입력 상태에서도 먹는다
@available(macOS 26.0, *)
@MainActor
final class EditorWindowController: NSWindowController, NSWindowDelegate {
    let model: EditorModel
    private var keyMonitor: Any?
    private var scrollMonitor: Any?
    var onClose: (() -> Void)?

    init(folder: URL) {
        model = EditorModel(folder: folder)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1400, height: 880),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false
        )
        window.title = model.title
        window.contentViewController = NSHostingController(rootView: EditorView(model: model))
        window.setContentSize(NSSize(width: 1400, height: 880))
        window.center()
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        installKeys()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show() {
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
        model.close()
        onClose?()
    }

    private func installKeys() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let window = self.window, event.window === window else { return event }
            // 글자 입력 칸(색 고르기 등)에 포커스가 있으면 건드리지 않는다
            if window.firstResponder is NSText { return event }
            return self.handle(event) ? nil : event
        }
        // ⌘ 또는 ⌥ + 스크롤 = 타임라인 확대·축소
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, event.window === self.window,
                  !event.modifierFlags.intersection([.command, .option]).isEmpty else { return event }
            let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 8
            self.model.zoomTimeline(by: exp(Double(delta) * 0.01))
            return nil
        }
    }

    private func handle(_ event: NSEvent) -> Bool {
        let cmd = event.modifierFlags.contains(.command)
        let shift = event.modifierFlags.contains(.shift)
        // 키를 누르고 있으면 같은 이벤트가 반복해서 온다. 화살표(프레임 이동) 말고는 한 번만 처리한다
        let isArrow = [kVK_LeftArrow, kVK_RightArrow].contains(Int(event.keyCode))
        if event.isARepeat && !isArrow { return true }
        switch Int(event.keyCode) {
        case kVK_Space: model.togglePlay(); return true
        case kVK_Delete, kVK_ForwardDelete: model.deleteSelection(); return true
        case kVK_LeftArrow: model.step(shift ? -1 : -1.0 / 30); return true
        case kVK_RightArrow: model.step(shift ? 1 : 1.0 / 30); return true
        case kVK_Home: model.seek(to: 0); return true
        case kVK_Escape: model.selection = nil; return true
        case kVK_End: model.seek(to: model.project.outputDuration); return true
        default: break
        }
        if cmd, event.keyCode == UInt16(kVK_ANSI_Equal) { model.zoomTimeline(by: 1.5); return true }
        if cmd, event.keyCode == UInt16(kVK_ANSI_Minus) { model.zoomTimeline(by: 1 / 1.5); return true }
        switch (KeyMap.key(event), cmd) {
        case ("z", true): shift ? model.redo() : model.undo(); return true
        case ("e", true): model.export(); return true
        case ("i", true): model.chooseFilesToImport(); return true
        case ("c", true): model.copySelection(); return true
        case ("x", true): model.cutSelection(); return true
        case ("v", true): model.paste(); return true
        case ("d", true): model.duplicateSelection(); return true
        case ("m", false): model.addBlurAtPlayhead(); return true
        case ("s", false): model.splitAtPlayhead(); return true
        case ("z", false): model.addZoomAtPlayhead(); return true
        case ("t", false): model.addTextAtPlayhead(); return true
        default: return false
        }
    }
}
