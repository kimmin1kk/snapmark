import AppKit
import Carbon.HIToolbox
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var hotKey: HotKey?
    private var session: CaptureSession?
    private var capturing = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let icon = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "Snapmark")
        icon?.isTemplate = true
        statusItem.button?.image = icon

        hotKey = HotKey(keyCode: kVK_ANSI_A, modifiers: optionKey) { [weak self] in
            self?.startCapture()
        }

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        // 처음 실행이면 화면 기록 권한 요청 창을 띄운다
        if !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
        }
    }

    // 메뉴를 열 때마다 상태(단축키 등록, 로그인 시 실행)를 새로 반영한다
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let capture = NSMenuItem(title: "영역 캡처", action: #selector(captureFromMenu), keyEquivalent: "a")
        capture.keyEquivalentModifierMask = [.option]
        capture.target = self
        menu.addItem(capture)

        if hotKey == nil {
            let warn = NSMenuItem(title: "⌥A 등록 실패: 다른 앱(iShot 등)이 쓰는 중", action: nil, keyEquivalent: "")
            warn.isEnabled = false
            menu.addItem(warn)
            let retry = NSMenuItem(title: "⌥A 다시 등록", action: #selector(retryHotKey), keyEquivalent: "")
            retry.target = self
            menu.addItem(retry)
        }

        if !CGPreflightScreenCaptureAccess() {
            let perm = NSMenuItem(title: "화면 기록 권한 열기…", action: #selector(openPrivacySettings), keyEquivalent: "")
            perm.target = self
            menu.addItem(perm)
        }

        menu.addItem(.separator())

        let folder = NSMenuItem(title: "저장 폴더 열기", action: #selector(openFolder), keyEquivalent: "")
        folder.target = self
        menu.addItem(folder)

        let login = NSMenuItem(title: "로그인 시 자동 실행", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Snapmark 종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func captureFromMenu() {
        // 메뉴가 닫힌 뒤에 찍어야 메뉴가 사진에 안 들어간다
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.startCapture() }
    }

    @objc private func retryHotKey() {
        hotKey = HotKey(keyCode: kVK_ANSI_A, modifiers: optionKey) { [weak self] in self?.startCapture() }
    }

    @objc private func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func openFolder() {
        try? FileManager.default.createDirectory(at: Output.folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(Output.folder)
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    func startCapture() {
        // 이미 캡처 중이면 ⌥A를 다시 눌러도 무시
        guard session == nil, !capturing else { return }
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            let alert = NSAlert()
            alert.messageText = "화면 기록 권한이 필요합니다"
            alert.informativeText = "시스템 설정 → 개인정보 보호 및 보안 → 화면 및 시스템 오디오 기록에서 Snapmark를 켜고, Snapmark를 다시 실행해 주세요."
            alert.addButton(withTitle: "설정 열기")
            alert.addButton(withTitle: "닫기")
            if alert.runModal() == .alertFirstButtonReturn { openPrivacySettings() }
            return
        }

        capturing = true
        // 오버레이가 뜨기 전에 창 목록을 받아 둔다
        let windows = WindowList.frontToBack()
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.capturing = false }
            do {
                let shots = try await Capturer.captureAllDisplays()
                let s = CaptureSession(shots: shots, windows: windows) { [weak self] in self?.session = nil }
                guard !s.isEmpty else { return }
                self.session = s
                s.show()
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }
}
