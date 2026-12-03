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

public struct RGBA: Equatable {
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

public struct Annotation: Equatable {
    public var shape: Shape
    public var color: RGBA
    public var lineWidth: CGFloat
    public var fontSize: CGFloat

    public init(shape: Shape, color: RGBA = .red, lineWidth: CGFloat = 3, fontSize: CGFloat = 20) {
        self.shape = shape
        self.color = color
        self.lineWidth = lineWidth
        self.fontSize = fontSize
    }

    /// 드래그 중인 도구로 만든 주석. 텍스트는 드래그로 만들지 않으므로 nil
    public static func make(tool: Tool, from start: CGPoint, to end: CGPoint, color: RGBA) -> Annotation? {
        let rect = Geometry.rect(from: start, to: end)
        switch tool {
        case .rectangle: return Annotation(shape: .rectangle(rect), color: color)
        case .ellipse: return Annotation(shape: .ellipse(rect), color: color)
        case .arrow: return Annotation(shape: .arrow(from: start, to: end), color: color)
        case .line: return Annotation(shape: .line(from: start, to: end), color: color)
        case .mosaic: return Annotation(shape: .mosaic(rect), color: color)
        case .text: return nil
        }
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
