import CoreGraphics

/// 좌표계 규칙
/// - 오버레이와 주석은 "디스플레이 로컬, y가 아래로 커지는 포인트" 좌표를 쓴다 (화면 왼쪽 위가 0,0).
/// - CGWindowList와 CGDisplayBounds는 전역 CG 좌표(주 화면 왼쪽 위 원점, y 아래)라서 디스플레이 원점만 빼면 된다.
/// - 캡처 이미지는 픽셀 단위다. 포인트 × 배율(scale) = 픽셀.
public enum Geometry {
    /// 점 p와 선분 a–b 사이의 가장 짧은 거리
    public static func distance(from p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let vx = b.x - a.x, vy = b.y - a.y
        let len2 = vx * vx + vy * vy
        guard len2 > 0 else { return hypot(p.x - a.x, p.y - a.y) }
        let t = min(max(((p.x - a.x) * vx + (p.y - a.y) * vy) / len2, 0), 1)
        return hypot(p.x - (a.x + t * vx), p.y - (a.y + t * vy))
    }

    /// 사각형 테두리의 손잡이 8개 (모서리 4개, 변 가운데 4개)
    public enum Handle: CaseIterable {
        case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
    }

    public static func handlePoint(_ h: Handle, of r: CGRect) -> CGPoint {
        switch h {
        case .topLeft: return CGPoint(x: r.minX, y: r.minY)
        case .top: return CGPoint(x: r.midX, y: r.minY)
        case .topRight: return CGPoint(x: r.maxX, y: r.minY)
        case .right: return CGPoint(x: r.maxX, y: r.midY)
        case .bottomRight: return CGPoint(x: r.maxX, y: r.maxY)
        case .bottom: return CGPoint(x: r.midX, y: r.maxY)
        case .bottomLeft: return CGPoint(x: r.minX, y: r.maxY)
        case .left: return CGPoint(x: r.minX, y: r.midY)
        }
    }

    /// 손잡이를 p로 끌었을 때의 새 사각형 (y 아래 좌표). 반대쪽 변은 그대로, 최소 크기를 지킨다
    public static func resize(_ r: CGRect, handle h: Handle, to p: CGPoint, minSize: CGFloat = 8) -> CGRect {
        var minX = r.minX, maxX = r.maxX, minY = r.minY, maxY = r.maxY
        switch h {
        case .topLeft, .left, .bottomLeft: minX = min(p.x, maxX - minSize)
        case .topRight, .right, .bottomRight: maxX = max(p.x, minX + minSize)
        default: break
        }
        switch h {
        case .topLeft, .top, .topRight: minY = min(p.y, maxY - minSize)
        case .bottomLeft, .bottom, .bottomRight: maxY = max(p.y, minY + minSize)
        default: break
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// 두 점으로 정규화된 사각형 (드래그 방향과 상관없이 width, height가 양수)
    public static func rect(from a: CGPoint, to b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    /// 전역 CG 사각형을 디스플레이 로컬 좌표로
    public static func displayLocal(_ rect: CGRect, displayOrigin: CGPoint) -> CGRect {
        rect.offsetBy(dx: -displayOrigin.x, dy: -displayOrigin.y)
    }

    /// 앞쪽 창부터 정렬된 목록에서 점을 포함하는 가장 앞의 창
    public static func frontmostRect(containing point: CGPoint, in framesFrontToBack: [CGRect]) -> CGRect? {
        framesFrontToBack.first { $0.contains(point) }
    }

    /// 포인트 사각형을 픽셀 사각형으로 (정수로 맞춤)
    public static func pixelRect(_ rect: CGRect, scale: CGFloat) -> CGRect {
        CGRect(
            x: (rect.minX * scale).rounded(),
            y: (rect.minY * scale).rounded(),
            width: (rect.width * scale).rounded(),
            height: (rect.height * scale).rounded()
        )
    }

    /// Shift를 누른 채 그릴 때: 선·화살표는 45° 단위, 사각형·원·모자이크는 정사각형
    public static func constrained(from start: CGPoint, to end: CGPoint, tool: Tool) -> CGPoint {
        let dx = end.x - start.x, dy = end.y - start.y
        switch tool {
        case .line, .arrow:
            let length = hypot(dx, dy)
            let step = CGFloat.pi / 4
            let angle = (atan2(dy, dx) / step).rounded() * step
            return CGPoint(x: start.x + cos(angle) * length, y: start.y + sin(angle) * length)
        case .rectangle, .ellipse, .mosaic:
            let side = max(abs(dx), abs(dy))
            return CGPoint(x: start.x + (dx < 0 ? -side : side), y: start.y + (dy < 0 ? -side : side))
        case .text, .pen:
            return end
        }
    }

    /// 꺾은선의 전체 길이
    public static func pathLength(_ points: [CGPoint]) -> CGFloat {
        zip(points, points.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
    }

    /// 점들을 모두 담는 가장 작은 사각형
    public static func boundingBox(_ points: [CGPoint]) -> CGRect {
        guard let first = points.first else { return .zero }
        var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
        for q in points {
            minX = min(minX, q.x); maxX = max(maxX, q.x)
            minY = min(minY, q.y); maxY = max(maxY, q.y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// 점을 사각형 안으로 끌어온다
    public static func clamp(_ point: CGPoint, to rect: CGRect) -> CGPoint {
        CGPoint(x: min(max(point.x, rect.minX), rect.maxX), y: min(max(point.y, rect.minY), rect.maxY))
    }
}
