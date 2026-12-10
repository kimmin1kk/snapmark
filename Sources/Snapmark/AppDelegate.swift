import AVFoundation
import AppKit
import SnapmarkCore
import Carbon.HIToolbox
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    /// 등록된 전역 단축키 (등록에 실패한 동작은 빠져 있다)
    private var hotKeys: [ShortcutAction: HotKey] = [:]
    private var session: CaptureSession?
    private var capturing = false

    // 녹화와 편집기 (macOS 26 이상에서만 만들어진다)
    private var recorder: AnyObject?
    private var recordTimer: Timer?
    private var indicator: AnyObject?
    private var editors: [AnyObject] = []
    /// 실행하자마자 편집기로 열 녹화 폴더 (개발용 --open)
    var folderToOpen: URL?
    /// 실행하자마자 돌릴 콘티 (개발용 --storyboard)
    var storyboardToRun: URL?

    private static let cameraKey = "recordCamera"
    /// 녹화할 때 카메라도 따로 찍는다 (편집기에서 작은 창으로 얹는다). 처음엔 꺼져 있다
    private var recordCamera: Bool {
        get { UserDefaults.standard.bool(forKey: Self.cameraKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.cameraKey) }
    }
    private static let micKey = "recordMicrophone"
    private var recordMicrophone: Bool {
        get { UserDefaults.standard.object(forKey: Self.micKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.micKey) }
    }

    /// 커서를 영상에 굽지 않고 기록해서 편집기가 다시 그린다 (크기·부드럽게·숨기기). 대신 모양은 늘 화살표
    private static let redrawCursorKey = "redrawCursor"
    private var redrawCursor: Bool {
        get { UserDefaults.standard.object(forKey: Self.redrawCursorKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.redrawCursorKey) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        setIdleIcon()

        registerHotKeys()
        ShortcutSettingsWindow.shared.register = { [weak self] action, shortcut in
            self?.register(action, shortcut) ?? false
        }
        ShortcutSettingsWindow.shared.suspend = { [weak self] on in
            if on { self?.hotKeys.removeAll() } else { self?.registerHotKeys() }
        }

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        // 메뉴 막대에는 안 보이지만, 입력 칸의 ⌘A·⌘C·⌘V·⌘X·⌘Z는 이 편집 메뉴를 거쳐서 동작한다 (없으면 붙여넣기가 안 된다)
        NSApp.mainMenu = Self.makeMainMenu()

        // 처음 실행이면 화면 기록 권한 요청 창을 띄운다
        if !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
        }
        if let folder = folderToOpen { openEditor(folder: folder) }
        // 개발용: Snapmark --shortcuts 로 켜면 단축키 창을 바로 연다
        if CommandLine.arguments.contains("--shortcuts") { ShortcutSettingsWindow.shared.show() }
        if let board = storyboardToRun, #available(macOS 26.0, *) {
            Task { @MainActor in
                do {
                    let runner = try StoryboardRunner(url: board)
                    exit(await runner.run())
                } catch {
                    print("Couldn't read the storyboard: \(error)")
                    exit(1)
                }
            }
        }
    }

    /// 앱을 끌 때 열린 편집기의 편집 상태를 저장한다 (창 닫기를 거치지 않으므로)
    func applicationWillTerminate(_ notification: Notification) {
        if #available(macOS 26.0, *) {
            for case let editor as EditorWindowController in editors { editor.model.saveNow() }
        }
    }

    private static func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: L("Snapmark 종료", "Quit Snapmark"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: L("편집", "Edit"))
        edit.addItem(NSMenuItem(title: L("실행 취소", "Undo"), action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: L("다시 실행", "Redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(redo)
        edit.addItem(.separator())
        edit.addItem(NSMenuItem(title: L("잘라내기", "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: L("복사", "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: L("붙여넣기", "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: L("모두 선택", "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = edit
        main.addItem(editItem)
        return main
    }

    private var isRecording: Bool { recorder != nil }

    private func setIdleIcon() {
        let icon = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "Snapmark")
        icon?.isTemplate = true
        statusItem.button?.image = icon
        statusItem.button?.title = ""
        statusItem.button?.contentTintColor = nil
    }

    // 메뉴를 열 때마다 상태(단축키 등록, 녹화 중, 로그인 시 실행)를 새로 반영한다
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if isRecording {
            let stop = NSMenuItem(title: L("녹화 멈추기", "Stop Recording"), action: #selector(toggleRecordingFromMenu), keyEquivalent: "r")
            stop.keyEquivalentModifierMask = [.option, .shift]
            stop.target = self
            menu.addItem(stop)
            if #available(macOS 26.0, *), let r = recorder as? ScreenRecorder {
                let ps = ShortcutStore.shortcut(for: .pause)
                let pause = NSMenuItem(title: r.isPaused ? L("녹화 계속", "Resume Recording") : L("녹화 일시정지", "Pause Recording"), action: #selector(togglePauseFromMenu), keyEquivalent: ps.menuKeyEquivalent)
                pause.keyEquivalentModifierMask = ps.cocoaModifiers
                pause.target = self
                menu.addItem(pause)
            }
            menu.addItem(.separator())
        }

        let cs = ShortcutStore.shortcut(for: .capture)
        let capture = NSMenuItem(title: L("영역 캡처", "Capture Area"), action: #selector(captureFromMenu), keyEquivalent: cs.menuKeyEquivalent)
        capture.keyEquivalentModifierMask = cs.cocoaModifiers
        capture.target = self
        menu.addItem(capture)

        if !isRecording {
            if #available(macOS 26.0, *) {
                let rs = ShortcutStore.shortcut(for: .record)
                let record = NSMenuItem(title: L("화면 녹화", "Record Screen"), action: #selector(toggleRecordingFromMenu), keyEquivalent: rs.menuKeyEquivalent)
                record.keyEquivalentModifierMask = rs.cocoaModifiers
                record.target = self
                menu.addItem(record)
            } else {
                let record = NSMenuItem(title: L("화면 녹화 (macOS 26 이상 필요)", "Record Screen (needs macOS 26 or later)"), action: nil, keyEquivalent: "")
                record.isEnabled = false
                menu.addItem(record)
            }
        }

        menu.addItem(historyMenu())

        let failed = ShortcutAction.allCases.filter { hotKeys[$0] == nil }
        if !failed.isEmpty {
            let which = failed.map { ShortcutStore.display($0) }.joined(separator: ", ")
            let warn = NSMenuItem(title: L("\(which) 등록 실패: 다른 앱(iShot 등)이 쓰는 중", "Couldn't register \(which): another app (such as iShot) uses it"), action: nil, keyEquivalent: "")
            warn.isEnabled = false
            menu.addItem(warn)
            let retry = NSMenuItem(title: L("단축키 다시 등록", "Register Shortcuts Again"), action: #selector(retryHotKey), keyEquivalent: "")
            retry.target = self
            menu.addItem(retry)
        }

        if !CGPreflightScreenCaptureAccess() {
            let perm = NSMenuItem(title: L("화면 기록 권한 열기…", "Open Screen Recording Settings…"), action: #selector(openPrivacySettings), keyEquivalent: "")
            perm.target = self
            menu.addItem(perm)
        }

        menu.addItem(.separator())

        if #available(macOS 26.0, *) {
            let mic = NSMenuItem(title: L("녹화할 때 마이크도 녹음", "Record Microphone Too"), action: #selector(toggleMicrophone), keyEquivalent: "")
            mic.target = self
            mic.state = recordMicrophone ? .on : .off
            menu.addItem(mic)
            let cam = NSMenuItem(title: L("녹화할 때 카메라도 찍기", "Record Camera Too"), action: #selector(toggleCamera), keyEquivalent: "")
            cam.target = self
            cam.state = recordCamera ? .on : .off
            menu.addItem(cam)

            let cursor = NSMenuItem(title: L("커서 다시 그리기 (크기·부드럽게)", "Redraw Cursor (size, smoothing)"), action: #selector(toggleRedrawCursor), keyEquivalent: "")
            cursor.target = self
            cursor.state = redrawCursor ? .on : .off
            cursor.toolTip = L("켜면 커서를 영상에 넣지 않고 편집기에서 다시 그립니다. 크기를 키우고 부드럽게 할 수 있지만 모양은 늘 화살표입니다.",
                               "Records the cursor separately and redraws it in the editor, so you can enlarge and smooth it. It is always drawn as an arrow.")
            menu.addItem(cursor)

            let newVideo = NSMenuItem(title: L("새 영상 편집…", "New Video Edit…"), action: #selector(newVideoEdit), keyEquivalent: "")
            newVideo.target = self
            newVideo.toolTip = L("녹화 없이 빈 편집기를 엽니다. 영상·이미지·음악을 가져와 편집하세요.", "Opens an empty editor. Bring in videos, images and music to edit.")
            menu.addItem(newVideo)

            // 최근 녹화·편집을 바로 연다
            let recent = RecordingStore.recent()
            if !recent.isEmpty {
                let item = NSMenuItem(title: L("최근 영상", "Recent Videos"), action: nil, keyEquivalent: "")
                let sub = NSMenu()
                for folder in recent {
                    let entry = NSMenuItem(title: folder.lastPathComponent, action: #selector(openRecentVideo(_:)), keyEquivalent: "")
                    entry.target = self
                    entry.representedObject = folder
                    sub.addItem(entry)
                }
                item.submenu = sub
                menu.addItem(item)
            }

            let open = NSMenuItem(title: L("영상 열어서 편집…", "Open Video to Edit…"), action: #selector(openRecording), keyEquivalent: "")
            open.target = self
            menu.addItem(open)

            let movies = NSMenuItem(title: L("녹화 폴더 열기", "Open Recordings Folder"), action: #selector(openRecordingsFolder), keyEquivalent: "")
            movies.target = self
            menu.addItem(movies)
        }

        // 자주 쓰는 색을 바꿨을 때만 보인다 (메뉴는 항목을 자동으로 켜서 isEnabled로는 끌 수 없다)
        if !PaletteMemory.isDefault {
            let resetPalette = NSMenuItem(title: L("자주 쓰는 색 기본값으로", "Reset Preset Colors"), action: #selector(resetPalette), keyEquivalent: "")
            resetPalette.target = self
            menu.addItem(resetPalette)
        }

        menu.addItem(saveLocationMenu())
        menu.addItem(languageMenu())

        let folder = NSMenuItem(title: L("스크린샷 폴더 열기", "Open Screenshots Folder"), action: #selector(openFolder), keyEquivalent: "")
        folder.target = self
        menu.addItem(folder)

        let login = NSMenuItem(title: L("로그인 시 자동 실행", "Open at Login"), action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        let shortcuts = NSMenuItem(title: L("단축키 바꾸기…", "Change Shortcuts…"), action: #selector(openShortcutSettings), keyEquivalent: "")
        shortcuts.target = self
        menu.addItem(shortcuts)

        menu.addItem(.separator())
        // 지금 버전, 업데이트 확인, 후원 (앱은 인터넷에 접속하지 않고, 브라우저로 Releases·Sponsors 페이지를 연다)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let about = NSMenuItem(title: "Snapmark \(version)", action: nil, keyEquivalent: "")
        about.isEnabled = false
        menu.addItem(about)
        let update = NSMenuItem(title: L("업데이트 확인…", "Check for Updates…"), action: #selector(checkForUpdates), keyEquivalent: "")
        update.target = self
        update.toolTip = L("브라우저로 최신 버전 페이지를 엽니다. Homebrew로 설치했다면 brew upgrade --cask snapmark",
                           "Opens the latest release page in your browser. With Homebrew: brew upgrade --cask snapmark")
        menu.addItem(update)
        let sponsor = NSMenuItem(title: L("후원하기…", "Sponsor Snapmark…"), action: #selector(openSponsors), keyEquivalent: "")
        sponsor.target = self
        sponsor.toolTip = L("브라우저로 GitHub Sponsors 페이지를 엽니다. 후원은 먼저 Apple 공증 비용에 씁니다",
                            "Opens the GitHub Sponsors page in your browser. Sponsorships go to Apple notarization first")
        menu.addItem(sponsor)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L("Snapmark 종료", "Quit Snapmark"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    /// 최근 캡처: 누르면 다시 복사, 각 항목의 하위 메뉴에서 저장·열기
    private func historyMenu() -> NSMenuItem {
        let item = NSMenuItem(title: L("최근 캡처", "Recent Captures"), action: nil, keyEquivalent: "")
        let sub = NSMenu()
        let entries = History.isEnabled ? History.store.entries() : []
        if entries.isEmpty {
            let empty = NSMenuItem(title: History.isEnabled ? L("아직 없음", "None yet") : L("기록이 꺼져 있음", "History is off"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
            sub.addItem(empty)
        }
        for url in entries {
            let entry = NSMenuItem(title: History.title(url), action: nil, keyEquivalent: "")
            entry.image = History.thumbnail(url)
            let actions = NSMenu()
            for (title, action) in [
                (L("복사", "Copy"), #selector(copyHistoryEntry(_:))),
                (L("화면에 고정", "Pin to Screen"), #selector(pinHistoryEntry(_:))),
                (L("스크린샷 폴더에 저장", "Save to Screenshots Folder"), #selector(saveHistoryEntry(_:))),
                (L("열기", "Open"), #selector(openHistoryEntry(_:))),
            ] {
                let a = NSMenuItem(title: title, action: action, keyEquivalent: "")
                a.target = self
                a.representedObject = url
                actions.addItem(a)
            }
            entry.submenu = actions
            sub.addItem(entry)
        }
        sub.addItem(.separator())
        let toggle = NSMenuItem(title: L("캡처 기록 남기기", "Keep Capture History"), action: #selector(toggleHistory), keyEquivalent: "")
        toggle.target = self
        toggle.state = History.isEnabled ? .on : .off
        toggle.toolTip = L("최근 \(History.limit)장을 이 맥에만 남깁니다. 끄면 지금까지 기록도 지웁니다.",
                           "Keeps the last \(History.limit) captures on this Mac only. Turning it off deletes them.")
        sub.addItem(toggle)
        if !entries.isEmpty {
            let clear = NSMenuItem(title: L("기록 지우기", "Clear History"), action: #selector(clearHistory), keyEquivalent: "")
            clear.target = self
            sub.addItem(clear)
        }
        item.submenu = sub
        return item
    }

    @objc private func copyHistoryEntry(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        if !Output.copy(pngAt: url) { NSSound.beep() }
    }

    @objc private func pinHistoryEntry(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        if !Pins.show(pngAt: url) { NSSound.beep() }
    }

    @objc private func saveHistoryEntry(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        do {
            let saved = try Output.save(png: Data(contentsOf: url))
            NSWorkspace.shared.activateFileViewerSelecting([saved])
        } catch {
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }

    @objc private func openHistoryEntry(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func toggleHistory() { History.isEnabled.toggle() }
    @objc private func clearHistory() { History.store.clear() }

    @objc private func checkForUpdates() {
        NSWorkspace.shared.open(URL(string: "https://github.com/kimmin1kk/snapmark/releases/latest")!)
    }

    @objc private func openSponsors() {
        NSWorkspace.shared.open(URL(string: "https://github.com/sponsors/kimmin1kk")!)
    }

    @objc private func captureFromMenu() {
        // 메뉴가 닫힌 뒤에 찍어야 메뉴가 사진에 안 들어간다
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.startCapture(mode: .screenshot) }
    }

    @objc private func togglePauseFromMenu() { togglePauseRecording() }

    func togglePauseRecording() {
        guard #available(macOS 26.0, *), let r = recorder as? ScreenRecorder else { return }
        r.togglePause()
        (indicator as? RecordingIndicator)?.setPaused(r.isPaused)
    }

    @objc private func toggleRecordingFromMenu() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.toggleRecording() }
    }

    @objc private func retryHotKey() { registerHotKeys() }

    @objc private func openShortcutSettings() { ShortcutSettingsWindow.shared.show() }

    /// 설정된 단축키를 모두 (다시) 등록한다. 등록된 것은 그대로 두고 빠진 것만
    private func registerHotKeys() {
        for action in ShortcutAction.allCases where hotKeys[action] == nil {
            hotKeys[action] = makeHotKey(action, ShortcutStore.shortcut(for: action))
        }
    }

    /// 한 동작의 단축키를 바꿔 등록해 본다. 안 되면 원래 것을 다시 등록하고 false
    private func register(_ action: ShortcutAction, _ shortcut: Shortcut) -> Bool {
        let old = ShortcutStore.shortcut(for: action)
        hotKeys[action] = nil
        if let new = makeHotKey(action, shortcut) {
            hotKeys[action] = new
            return true
        }
        hotKeys[action] = makeHotKey(action, old)
        return false
    }

    private func makeHotKey(_ action: ShortcutAction, _ s: Shortcut) -> HotKey? {
        HotKey(keyCode: s.keyCode, modifiers: s.carbonModifiers) { [weak self] in
            switch action {
            case .capture: self?.startCapture(mode: .screenshot)
            case .record: self?.toggleRecording()
            case .pause: self?.togglePauseRecording()
            }
        }
    }

    @objc private func toggleMicrophone() { recordMicrophone.toggle() }
    @objc private func toggleCamera() { recordCamera.toggle() }
    @objc private func toggleRedrawCursor() { redrawCursor.toggle() }

    @objc private func resetPalette() { PaletteMemory.reset() }

    /// 언어 하위 메뉴: 시스템 설정 따르기 / 한국어 / English (제목은 두 언어로 적어 어느 언어에서든 찾을 수 있게)
    private func languageMenu() -> NSMenuItem {
        let item = NSMenuItem(title: "언어 / Language", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (lang, title) in [(AppLanguage.system, L("시스템 설정 따르기", "Use System Language")), (.ko, "한국어"), (.en, "English")] {
            let i = NSMenuItem(title: title, action: #selector(chooseLanguage(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = lang.rawValue
            i.state = AppLanguage.setting == lang ? .on : .off
            sub.addItem(i)
        }
        item.submenu = sub
        return item
    }

    @objc private func chooseLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let lang = AppLanguage(rawValue: raw) else { return }
        AppLanguage.setting = lang
        NSApp.mainMenu = Self.makeMainMenu()
    }

    /// 저장 위치 하위 메뉴: 지금 경로(누르면 Finder), 바꾸기…, 바꿨으면 기본 위치로
    private func saveLocationMenu() -> NSMenuItem {
        let item = NSMenuItem(title: L("저장 위치", "Save Location"), action: nil, keyEquivalent: "")
        let sub = NSMenu()
        var locations: [SaveLocation] = [.screenshots]
        if #available(macOS 26.0, *) { locations.append(.recordings) }
        for (i, loc) in locations.enumerated() {
            if i > 0 { sub.addItem(.separator()) }
            let current = NSMenuItem(title: "\(loc.title): \(loc.displayPath)", action: #selector(revealSaveLocation(_:)), keyEquivalent: "")
            current.target = self
            current.representedObject = loc.title
            current.toolTip = L("Finder에서 열기", "Show in Finder")
            sub.addItem(current)
            let change = NSMenuItem(title: L("\(loc.title) 저장 위치 바꾸기…", "Change \(loc.title) Location…"), action: #selector(chooseSaveLocation(_:)), keyEquivalent: "")
            change.target = self
            change.representedObject = loc.title
            sub.addItem(change)
            if loc.isCustom {
                let path = (loc.defaultURL.path as NSString).abbreviatingWithTildeInPath
                let reset = NSMenuItem(title: L("기본 위치로 (\(path))", "Reset to Default (\(path))"), action: #selector(resetSaveLocation(_:)), keyEquivalent: "")
                reset.target = self
                reset.representedObject = loc.title
                sub.addItem(reset)
            }
        }
        item.submenu = sub
        return item
    }

    private func location(_ sender: NSMenuItem) -> SaveLocation? {
        SaveLocation.allCases.first { $0.title == sender.representedObject as? String }
    }

    @objc private func revealSaveLocation(_ sender: NSMenuItem) {
        if let loc = location(sender) { NSWorkspace.shared.open(loc.url) }
    }

    @objc private func chooseSaveLocation(_ sender: NSMenuItem) {
        guard let loc = location(sender) else { return }
        // 메뉴가 닫힌 뒤에 창을 띄운다
        DispatchQueue.main.async { loc.choose() }
    }

    @objc private func resetSaveLocation(_ sender: NSMenuItem) {
        location(sender)?.set(nil)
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

    @objc private func openRecordingsFolder() {
        try? FileManager.default.createDirectory(at: RecordingStore.root, withIntermediateDirectories: true)
        NSWorkspace.shared.open(RecordingStore.root)
    }

    /// 녹화 없이 빈 프로젝트를 만들어 편집기를 연다
    @objc private func newVideoEdit() {
        guard #available(macOS 26.0, *) else { return }
        do {
            let folder = try RecordingStore.newFolder(prefix: "Snapmark Edit")
            RecordingStore.save(VideoProject(), to: RecordingStore.projectURL(in: folder))
            openEditor(folder: folder)
        } catch {
            let alert = NSAlert()
            alert.messageText = L("새 영상 폴더를 만들지 못했습니다", "Couldn't create a folder for the new video")
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    @objc private func openRecentVideo(_ sender: NSMenuItem) {
        guard #available(macOS 26.0, *), let folder = sender.representedObject as? URL else { return }
        openEditor(folder: folder)
    }

    @objc private func openRecording() {
        guard #available(macOS 26.0, *) else { return }
        try? FileManager.default.createDirectory(at: RecordingStore.root, withIntermediateDirectories: true)
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = RecordingStore.root
        panel.message = L("편집할 녹화 폴더를 고르세요", "Choose a recording folder to edit")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard RecordingStore.isRecordingFolder(url) else {
            let alert = NSAlert()
            alert.messageText = L("Snapmark 녹화 폴더가 아닙니다", "This is not a Snapmark recording folder")
            alert.informativeText = L("recording.mov나 project.json이 들어 있는 폴더를 골라 주세요.", "Choose a folder that contains recording.mov or project.json.")
            alert.runModal()
            return
        }
        openEditor(folder: url)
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

    // MARK: - 스크린샷 / 녹화 대상 고르기

    func startCapture(mode: CaptureSession.Mode) {
        // 이미 캡처 중이거나 녹화 중이면 무시
        guard session == nil, !capturing, !isRecording, !ScrollCapture.isRunning else { return }
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            let alert = NSAlert()
            alert.messageText = L("화면 기록 권한이 필요합니다", "Screen recording permission is needed")
            alert.informativeText = L("시스템 설정 → 개인정보 보호 및 보안 → 화면 및 시스템 오디오 기록에서 Snapmark를 켜고, Snapmark를 다시 실행해 주세요.", "Turn on Snapmark in System Settings → Privacy & Security → Screen & System Audio Recording, then reopen Snapmark.")
            alert.addButton(withTitle: L("설정 열기", "Open Settings"))
            alert.addButton(withTitle: L("닫기", "Close"))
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
                let s = CaptureSession(shots: shots, windows: windows, mode: mode) { [weak self] in self?.session = nil }
                guard !s.isEmpty else { return }
                if mode == .record {
                    s.onRecordTarget = { [weak self] target in self?.beginRecording(target) }
                }
                self.session = s
                s.show()
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }

    // MARK: - 녹화

    func toggleRecording() {
        guard #available(macOS 26.0, *) else {
            let alert = NSAlert()
            alert.messageText = L("화면 녹화는 macOS 26 이상에서 쓸 수 있습니다", "Screen recording needs macOS 26 or later")
            alert.runModal()
            return
        }
        if let recorder = recorder as? ScreenRecorder {
            recorder.stop()
        } else {
            startCapture(mode: .record)
        }
    }

    private func beginRecording(_ target: RecordTarget) {
        guard #available(macOS 26.0, *) else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let mic = await self.microphoneAllowed()
            // 콘티 녹화는 카메라를 찍지 않는다 (지켜보는 사람이 없다)
            let camera = self.recordCamera && !StoryboardRunner.isRunning
            // 녹화 영역 테두리와 3초 카운트다운
            let indicator = RecordingIndicator(target: target)
            self.indicator = indicator
            guard await indicator.countdown() else { indicator.close(); self.indicator = nil; return }
            do {
                let folder = try RecordingStore.newFolder()
                let r = ScreenRecorder(target: target, folder: folder)
                r.onFinished = { [weak self] result in
                    guard let self else { return }
                    self.recorder = nil
                    self.recordTimer?.invalidate()
                    self.recordTimer = nil
                    (self.indicator as? RecordingIndicator)?.close()
                    self.indicator = nil
                    self.setIdleIcon()
                    switch result {
                    case .success(let folder): self.openEditor(folder: folder)
                    case .failure(let error) where error is CancellationError: break // 버린 녹화
                    case .failure(let error): NSAlert(error: error).runModal()
                    }
                }
                indicator.onStop = { [weak r] in r?.stop() }
                indicator.onCancel = { [weak r] in r?.discard() }
                indicator.onTogglePause = { [weak self] in self?.togglePauseRecording() }
                // 화면이 잠기면 저절로 쉰다. 콘티 녹화는 잠금이 풀리면 저절로 이어 간다
                r.resumesAfterUnlock = StoryboardRunner.isRunning
                r.onLockPause = { [weak indicator] paused in indicator?.setPaused(paused) }
                recorder = r
                showRecordingIcon(clock: r.clock)
                indicator.showRecording(clock: r.clock)
                // 콘티 실행 중에는 Snapmark 창도 녹화 (빼면 데모 무대 뒤 화면이 찍힌다)
                try await r.start(microphone: mic, camera: camera, redrawCursor: redrawCursor, includeSelf: StoryboardRunner.isRunning)
                if let session = r.cameraSession { indicator.showCamera(session) }
            } catch {
                recorder = nil
                recordTimer?.invalidate()
                indicator.close()
                self.indicator = nil
                setIdleIcon()
                NSAlert(error: error).runModal()
            }
        }
    }

    /// 마이크 녹음을 켜 뒀으면 권한을 확인하고, 처음이면 묻는다. 거절했으면 마이크 없이 녹화
    private func microphoneAllowed() async -> Bool {
        guard recordMicrophone else { return false }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }

    /// 메뉴 막대 아이콘을 빨간 녹화 표시와 경과 시간으로 바꾼다. 아이콘을 누르면 메뉴에서 멈출 수 있다
    private func showRecordingIcon(clock: RecordingClock) {
        let update = { [weak self] in
            guard let self else { return }
            let s = Int(clock.elapsed())
            let icon = NSImage(systemSymbolName: clock.isPaused ? "pause.circle.fill" : "record.circle.fill", accessibilityDescription: L("녹화 중", "Recording"))
            icon?.isTemplate = true
            self.statusItem.button?.image = icon
            self.statusItem.button?.contentTintColor = clock.isPaused ? .systemYellow : .systemRed
            self.statusItem.button?.imagePosition = .imageLeading
            self.statusItem.button?.title = String(format: " %d:%02d", s / 60, s % 60)
        }
        update()
        recordTimer?.invalidate()
        let timer = Timer(timeInterval: 0.5, repeats: true) { _ in MainActor.assumeIsolated { update() } }
        RunLoop.main.add(timer, forMode: .common)
        recordTimer = timer
    }

    private func openEditor(folder: URL) {
        guard #available(macOS 26.0, *) else { return }
        let editor = EditorWindowController(folder: folder)
        editor.onClose = { [weak self, weak editor] in
            self?.editors.removeAll { $0 === editor }
        }
        editors.append(editor)
        editor.show()
    }
}
