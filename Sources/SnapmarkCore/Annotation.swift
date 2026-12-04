import CoreGraphics
import Foundation

public enum Tool: String, CaseIterable {
    case rectangle, ellipse, arrow, line, mosaic, text

    /// 편집 중 누르는 단축키 (수정 키 없이)
    public var shortcut: String {
        switch self {
        case .rectangle: return "r"
        case .ellipse: return "o"
        case .arrow: return "a"
        case .line: return "l"
        case .mosaic: return "m"
        case .text: return "t"
        }
    }

    public static func forShortcut(_ key: String) -> Tool? {
        allCases.first { $0.shortcut == key }
    }
}

public struct RGBA: Equatable, Codable {
    public var r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat

    public init(r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    public var cgColor: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }

    public static let red = RGBA(r: 0.94, g: 0.25, b: 0.26)
    public static let yellow = RGBA(r: 1.0, g: 0.80, b: 0.0)
    public static let green = RGBA(r: 0.0, g: 0.67, b: 0.33)
    public static let blue = RGBA(r: 0.10, g: 0.45, b: 1.0)
    public static let black = RGBA(r: 0.12, g: 0.12, b: 0.12)
    public static let white = RGBA(r: 1.0, g: 1.0, b: 1.0)

    /// 도구막대 색 순서 (숫자 키 1~6)
    public static let palette: [RGBA] = [.red, .yellow, .green, .blue, .black, .white]
}

/// 좌표는 모두 디스플레이 로컬, y 아래 포인트
public enum Shape: Equatable {
    case rectangle(CGRect)
    case ellipse(CGRect)
    case arrow(from: CGPoint, to: CGPoint)
    case line(from: CGPoint, to: CGPoint)
    case mosaic(CGRect)
    /// origin은 글자 상자의 왼쪽 위
    case text(String, origin: CGPoint)
}

/// 도구별 크기 범위. 툴바 아래 슬라이더, [ ] 키, 스크롤로 바꾼다
public struct SizeRange: Equatable {
    public let min: CGFloat
    public let max: CGFloat
    public let defaultValue: CGFloat
    /// [ ] 키와 스크롤 한 칸에 바뀌는 양
    public let step: CGFloat

    public func clamp(_ v: CGFloat) -> CGFloat { Swift.min(Swift.max(v.rounded(), min), max) }

    /// 슬라이더 위치(0...1) → 값 (정수로 맞춤)
    public func value(atFraction t: CGFloat) -> CGFloat { clamp(min + Swift.min(Swift.max(t, 0), 1) * (max - min)) }

    /// 값 → 슬라이더 위치(0...1)
    public func fraction(of v: CGFloat) -> CGFloat { (clamp(v) - min) / (max - min) }
}

public enum Sizes {
    public enum Kind: String { case stroke, text, mosaic }

    /// 선 굵기 (포인트)
    public static let stroke = SizeRange(min: 1, max: 20, defaultValue: 3, step: 1)
    /// 글자 크기 (포인트)
    public static let text = SizeRange(min: 10, max: 72, defaultValue: 20, step: 2)
    /// 모자이크 칸 한 변 (포인트). 클수록 세게 뭉갠다
    public static let mosaic = SizeRange(min: 3, max: 48, defaultValue: 10, step: 3)

    public static func kind(for tool: Tool?) -> Kind {
        switch tool {
        case .text: return .text
        case .mosaic: return .mosaic
        default: return .stroke
        }
    }

    public static func range(for kind: Kind) -> SizeRange {
        switch kind {
        case .stroke: return stroke
        case .text: return text
        case .mosaic: return mosaic
        }
    }
}

public struct Annotation: Equatable {
    public var shape: Shape
    public var color: RGBA
    public var lineWidth: CGFloat
    public var fontSize: CGFloat
    /// 텍스트 서체의 PostScript 이름. nil이면 시스템 서체(굵게)
    public var fontName: String?
    public var mosaicBlock: CGFloat

    public init(shape: Shape, color: RGBA = .red, lineWidth: CGFloat = 3, fontSize: CGFloat = 20,
                fontName: String? = nil, mosaicBlock: CGFloat = 10) {
        self.shape = shape
        self.color = color
        self.lineWidth = lineWidth
        self.fontSize = fontSize
        self.fontName = fontName
        self.mosaicBlock = mosaicBlock
    }

    /// 텍스트 주석이 차지하는 사각형 (다시 고치려고 클릭했는지 확인할 때 쓴다). 텍스트가 아니면 nil
    public var textBounds: CGRect? {
        guard case .text(let s, let origin) = shape else { return nil }
        return Renderer.textBounds(s, origin: origin, fontSize: fontSize, fontName: fontName)
    }

    /// 드래그 중인 도구로 만든 주석. 텍스트는 드래그로 만들지 않으므로 nil
    public static func make(tool: Tool, from start: CGPoint, to end: CGPoint, color: RGBA,
                            lineWidth: CGFloat = 3, mosaicBlock: CGFloat = 10) -> Annotation? {
        let rect = Geometry.rect(from: start, to: end)
        let shape: Shape
        switch tool {
        case .rectangle: shape = .rectangle(rect)
        case .ellipse: shape = .ellipse(rect)
        case .arrow: shape = .arrow(from: start, to: end)
        case .line: shape = .line(from: start, to: end)
        case .mosaic: shape = .mosaic(rect)
        case .text: return nil
        }
        return Annotation(shape: shape, color: color, lineWidth: lineWidth, mosaicBlock: mosaicBlock)
    }

    /// 실수로 찍은 점 같은 너무 작은 주석은 버린다
    public var isMeaningful: Bool {
        switch shape {
        case .rectangle(let r), .ellipse(let r), .mosaic(let r):
            return r.width >= 3 && r.height >= 3
        case .arrow(let a, let b), .line(let a, let b):
            return hypot(b.x - a.x, b.y - a.y) >= 4
        case .text(let s, _):
            return !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
}
