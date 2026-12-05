import AppKit
import SnapmarkCore

/// 최근 캡처 기록 (메뉴의 "최근 캡처"). 이 맥의 ~/Library/Application Support/Snapmark/History에만 남는다
enum History {
    static let limit = 20
    private static let enabledKey = "captureHistory"

    static var store: CaptureHistory {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return CaptureHistory(folder: support.appendingPathComponent("Snapmark/History", isDirectory: true), limit: limit)
    }

    /// 기본은 켜짐
    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: enabledKey)
            if !newValue { store.clear() }
        }
    }

    static func record(_ image: CGImage, scale: CGFloat) {
        guard isEnabled, let png = Output.png(image, scale: scale) else { return }
        let store = store
        Task.detached(priority: .utility) { try? store.add(png) }
    }

    /// 메뉴에 띄울 작은 그림 (높이 40pt, 너비는 최대 120pt)
    static func thumbnail(_ url: URL) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 240,
              ] as CFDictionary) else { return nil }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let s = min(40 / h, 120 / w)
        return NSImage(cgImage: cg, size: NSSize(width: max(1, w * s), height: max(1, h * s)))
    }

    /// "오늘 14:03", "어제 09:12", "12월 3일 18:40"
    static func title(_ url: URL) -> String {
        guard let date = CaptureHistory.date(of: url) else { return url.deletingPathExtension().lastPathComponent }
        let time = date.formatted(date: .omitted, time: .shortened)
        let cal = Calendar.current
        if cal.isDateInToday(date) { return L("오늘 \(time)", "Today \(time)") }
        if cal.isDateInYesterday(date) { return L("어제 \(time)", "Yesterday \(time)") }
        return date.formatted(.dateTime.month().day().hour().minute())
    }
}
