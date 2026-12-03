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

/// 도구 종류별 크기(선 굵기, 글자 크기, 모자이크 세기)를 기억한다
enum SizeMemory {
    private static func key(_ kind: Sizes.Kind) -> String { "size.\(kind.rawValue)" }

    static func load() -> [Sizes.Kind: CGFloat] {
        var out: [Sizes.Kind: CGFloat] = [:]
        for kind in [Sizes.Kind.stroke, .text, .mosaic] {
            if let v = UserDefaults.standard.object(forKey: key(kind)) as? Double {
                out[kind] = Sizes.range(for: kind).clamp(CGFloat(v))
            }
        }
        return out
    }

    static func save(_ sizes: [Sizes.Kind: CGFloat]) {
        for (kind, v) in sizes { UserDefaults.standard.set(Double(v), forKey: key(kind)) }
    }
}
