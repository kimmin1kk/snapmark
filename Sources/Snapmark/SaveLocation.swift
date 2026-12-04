import AppKit

/// 스크린샷·녹화 저장 위치. 기본값은 ~/Pictures/Snapmark, ~/Movies/Snapmark이고 메뉴에서 바꿀 수 있다.
/// 바꾼 폴더가 사라졌거나 만들 수 없으면 기본 위치를 쓴다
enum SaveLocation: CaseIterable {
    case screenshots, recordings

    var title: String {
        switch self {
        case .screenshots: return L("스크린샷", "Screenshots")
        case .recordings: return L("녹화", "Recordings")
        }
    }

    var defaultURL: URL {
        let dir: FileManager.SearchPathDirectory = self == .screenshots ? .picturesDirectory : .moviesDirectory
        return FileManager.default.urls(for: dir, in: .userDomainMask)[0].appendingPathComponent("Snapmark", isDirectory: true)
    }

    private var key: String { self == .screenshots ? "saveFolder.screenshots" : "saveFolder.recordings" }

    var customURL: URL? {
        guard let path = UserDefaults.standard.string(forKey: key) else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    var isCustom: Bool { customURL != nil }

    /// 지금 쓸 폴더 (없으면 만든다)
    var url: URL {
        if let custom = customURL,
           (try? FileManager.default.createDirectory(at: custom, withIntermediateDirectories: true)) != nil {
            return custom
        }
        return defaultURL
    }

    /// nil이면 기본 위치로 되돌린다
    func set(_ url: URL?) {
        if let url { UserDefaults.standard.set(url.path, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
    }

    /// 메뉴에 보여 줄 짧은 경로 (~/…)
    var displayPath: String { (url.path as NSString).abbreviatingWithTildeInPath }

    /// 폴더 고르기 창을 띄워 저장 위치를 바꾼다
    @MainActor
    func choose() {
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = url
        panel.prompt = L("여기에 저장", "Save Here")
        panel.message = L("\(title)을 저장할 폴더를 고르세요", "Choose where to save \(title.lowercased())")
        if panel.runModal() == .OK, let chosen = panel.url {
            set(chosen == defaultURL ? nil : chosen)
        }
    }
}
