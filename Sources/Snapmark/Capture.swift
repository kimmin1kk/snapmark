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

enum WindowList {
    /// 화면에 보이는 일반 창의 테두리, 앞쪽 창부터 (전역 CG 좌표)
    /// 오버레이를 띄우기 전에 불러야 한다
    static func frontToBack() -> [CGRect] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        let myPID = ProcessInfo.processInfo.processIdentifier
        return list.compactMap { info in
            guard
                (info[kCGWindowLayer as String] as? Int) == 0,
                (info[kCGWindowOwnerPID as String] as? Int32) != myPID,
                ((info[kCGWindowAlpha as String] as? Double) ?? 1) > 0.01,
                let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                bounds.width >= 40, bounds.height >= 40
            else { return nil }
            return bounds
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
