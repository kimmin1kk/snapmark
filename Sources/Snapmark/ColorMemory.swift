import AppKit
import SnapmarkCore

extension RGBA {
    /// 색상 패널의 색을 sRGB로 바꾼다 (회색조·패턴 색도 sRGB로 변환, 변환이 안 되면 nil)
    init?(_ color: NSColor) {
        guard let c = color.usingColorSpace(.sRGB) else { return nil }
        self.init(r: c.redComponent, g: c.greenComponent, b: c.blueComponent, a: 1)
    }
}

/// 마지막에 쓴 색을 기억한다 (UserDefaults)
enum ColorMemory {
    private static let key = "lastColor"

    static var last: RGBA {
        get {
            guard let v = UserDefaults.standard.array(forKey: key) as? [Double], v.count == 3 else { return .red }
            return RGBA(r: v[0], g: v[1], b: v[2])
        }
        set {
            UserDefaults.standard.set([Double(newValue.r), Double(newValue.g), Double(newValue.b)], forKey: key)
        }
    }
}
