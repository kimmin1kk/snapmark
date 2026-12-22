import AppKit
import ScreenCaptureKit

/// 디스플레이 하나를 찍은 결과
struct DisplayShot {
    let displayID: CGDirectDisplayID
    /// 디스플레이 전체, 픽셀 단위
    let image: CGImage
    /// 전역 CG 좌표 (포인트, 주 화면 왼쪽 위 원점, y 아래)
    let frame: CGRect

    var scale: CGFloat { CGFloat(image.width) / max(1, frame.width) }
}

enum Capturer {
    /// 연결된 모든 디스플레이를 원본 해상도로 찍는다 (커서 제외)
    static func captureAllDisplays() async throws -> [DisplayShot] {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        var shots: [DisplayShot] = []
        for display in content.displays {
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let config = SCStreamConfiguration()
            let scale = CGFloat(filter.pointPixelScale)
            config.width = Int((filter.contentRect.width * scale).rounded())
            config.height = Int((filter.contentRect.height * scale).rounded())
            config.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            shots.append(DisplayShot(displayID: display.displayID, image: image, frame: CGDisplayBounds(display.displayID)))
        }
        return shots
    }
}

extension Capturer {
    /// 창 하나만 찍는다. 다른 창에 가려져 있어도 창 내용 그대로 나온다 (그림자 제외)
    static func captureWindow(id: CGWindowID) async throws -> CGImage? {
        try await captureWindowWithScale(id: id)?.image
    }

    /// 창 이미지와, 포인트당 픽셀 수
    static func captureWindowWithScale(id: CGWindowID) async throws -> (image: CGImage, scale: CGFloat)? {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let window = content.windows.first(where: { $0.windowID == id }) else { return nil }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        let scale = CGFloat(filter.pointPixelScale)
        config.width = Int((filter.contentRect.width * scale).rounded())
        config.height = Int((filter.contentRect.height * scale).rounded())
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        return (try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config), scale)
    }

    /// 화면의 한 영역 (전역 CG 좌표, 포인트). 디스플레이 하나 안에 다 들어가지 않으면 nil
    static func captureRegion(_ rect: CGRect) async throws -> (image: CGImage, scale: CGFloat)? {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { CGDisplayBounds($0.displayID).contains(rect) }) else { return nil }
        let bounds = CGDisplayBounds(display.displayID)
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let config = SCStreamConfiguration()
        let scale = CGFloat(filter.pointPixelScale)
        config.sourceRect = rect.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        config.width = Int((rect.width * scale).rounded())
        config.height = Int((rect.height * scale).rounded())
        config.showsCursor = false
        return (try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config), scale)
    }
}

/// 화면에 보이는 창 하나
struct WindowEntry {
    let id: CGWindowID
    /// 창 테두리 (좌표계는 쓰는 곳에 따라 전역 또는 디스플레이 로컬)
    let frame: CGRect
    var pid: Int32 = 0
    var app = ""
    /// 화면 기록 권한이 있을 때만 읽힌다
    var title: String?
}

enum WindowList {
    /// 화면에 보이는 일반 창, 앞쪽 창부터 (전역 CG 좌표)
    /// 오버레이를 띄우기 전에 불러야 한다
    static func frontToBack() -> [WindowEntry] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        let myPID = ProcessInfo.processInfo.processIdentifier
        return list.compactMap { info in
            guard
                (info[kCGWindowLayer as String] as? Int) == 0,
                let number = info[kCGWindowNumber as String] as? NSNumber,
                (info[kCGWindowOwnerPID as String] as? Int32) != myPID,
                ((info[kCGWindowAlpha as String] as? Double) ?? 1) > 0.01,
                let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                bounds.width >= 40, bounds.height >= 40
            else { return nil }
            return WindowEntry(id: number.uint32Value, frame: bounds,
                               pid: (info[kCGWindowOwnerPID as String] as? Int32) ?? 0,
                               app: (info[kCGWindowOwnerName as String] as? String) ?? "",
                               title: info[kCGWindowName as String] as? String)
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
