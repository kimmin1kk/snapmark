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

/// 자주 쓰는 색 6칸을 기억한다. 처음에는 기본 팔레트
enum PaletteMemory {
    private static let key = "palette"

    static var colors: [RGBA] {
        get {
            guard let raw = UserDefaults.standard.array(forKey: key) as? [[Double]], raw.count == RGBA.palette.count,
                  raw.allSatisfy({ $0.count == 3 })
            else { return RGBA.palette }
            return raw.map { RGBA(r: $0[0], g: $0[1], b: $0[2]) }
        }
        set {
            UserDefaults.standard.set(newValue.map { [Double($0.r), Double($0.g), Double($0.b)] }, forKey: key)
        }
    }

    static var isDefault: Bool { colors == RGBA.palette }

    static func reset() { UserDefaults.standard.removeObject(forKey: key) }
}
