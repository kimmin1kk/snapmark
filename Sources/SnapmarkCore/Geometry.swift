import CoreGraphics

/// 좌표계 규칙
/// - 오버레이와 주석은 "디스플레이 로컬, y가 아래로 커지는 포인트" 좌표를 쓴다 (화면 왼쪽 위가 0,0).
/// - CGWindowList와 CGDisplayBounds는 전역 CG 좌표(주 화면 왼쪽 위 원점, y 아래)라서 디스플레이 원점만 빼면 된다.
/// - 캡처 이미지는 픽셀 단위다. 포인트 × 배율(scale) = 픽셀.
public enum Geometry {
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
        case .text:
            return end
        }
    }

    /// 점을 사각형 안으로 끌어온다
    public static func clamp(_ point: CGPoint, to rect: CGRect) -> CGPoint {
        CGPoint(x: min(max(point.x, rect.minX), rect.maxX), y: min(max(point.y, rect.minY), rect.maxY))
    }
}
